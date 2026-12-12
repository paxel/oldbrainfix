import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
/// copy the picker made deleted, whatever happens.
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
    expect(inField('payee', 'Empfänger'), findsOneWidget);
    expect(inField('text', 'Verwendungszweck'), findsOneWidget);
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
    // No payee.
    await tap(tester, key('statement-column-payee'));
    await tap(tester, key('statement-column-payee-none'));
    expect(inField('payee', 'None'), findsOneWidget);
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
        text: 'Verwendungszweck',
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
}
