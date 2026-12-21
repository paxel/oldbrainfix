import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations_en.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/category_settings.dart';
import 'package:oldbrainfix/src/finances_screen.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'fake_files.dart';
import 'fake_import.dart';

/// The Finances page (obf-1283): reached from the Dashboard, its This
/// month card, its search for Accounts only with ✕ and All, its actions,
/// the switch "AI reads the bank details" (obf-1362), and the Accounts
/// as compact cards with their balance that select as a Note list's do.
void main() {
  final en = AppLocalizationsEn();
  late Store store;
  late Announcements announcements;
  late Directory dir;
  late FakeFiles files;

  setUp(() {
    store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    announcements = Announcements();
    dir = Directory.systemTemp.createTempSync('finances_');
    files = FakeFiles(dir);
  });
  tearDown(() {
    announcements.dispose();
    dir.deleteSync(recursive: true);
    store.close();
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        folders: FakeImportFolders(),
        files: files,
        announcements: announcements,
        startOnDashboard: true,
      ),
    );
    await tester.pumpAndSettle();
    final finances = find.byKey(const ValueKey('dashboard-finances'));
    await tester.ensureVisible(finances);
    await tester.pumpAndSettle();
    await tester.tap(finances);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// An Account named [name] in [currency], in [place].
  String account(String name, {String currency = 'EUR', String? place}) {
    final id = Notes(store).capture(name, place: place).id;
    AccountNotes(store).make(id, currency);
    return id;
  }

  Finder card(String text) => find.descendant(
    of: find.byType(FinancesScreen),
    // Not the search field's text.
    matching: find.byWidgetPredicate(
      (widget) => widget is Text && (widget.data ?? '').contains(text),
    ),
  );

  testWidgets('the Dashboard opens it, listing every Account by name with '
      'its balance and nothing else', (tester) async {
    final giro = account('Giro');
    account('Cash');
    Notes(store).capture('Giro is no Account');
    AccountNotes(store).add(giro, date: Day.of(DateTime.now()), amount: 12345);
    await start(tester);
    expect(find.byType(FinancesScreen), findsOneWidget);
    expect(card('Giro'), findsWidgets);
    expect(card('Cash'), findsOneWidget);
    expect(card('Giro is no Account'), findsNothing);
    expect(card(en.accountBalance('123.45 EUR')), findsOneWidget);
    final cash = tester.getTopLeft(card('Cash')).dy;
    final giroAt = tester.getTopLeft(card('Giro').first).dy;
    expect(cash, lessThan(giroAt));
  });

  testWidgets('This month adds up every Account shown per currency with '
      'the categories most spent on', (tester) async {
    final today = Day.of(DateTime.now());
    final giro = account('Giro');
    final cash = account('Cash');
    final franc = account('Franken', currency: 'CHF');
    final accounts = AccountNotes(store);
    accounts.add(giro, date: today, amount: 200000, category: 'Salary');
    accounts.add(
      giro,
      date: today,
      amount: -5000,
      category: 'oldbrainfix.food',
    );
    accounts.add(cash, date: today, amount: -2000, category: 'Bus');
    accounts.add(cash, date: today, amount: -1000, category: 'Toys');
    accounts.add(cash, date: today, amount: -500, category: 'Gifts');
    accounts.add(franc, date: today, amount: -700);
    await start(tester);
    expect(find.byKey(const ValueKey('finances-this-month')), findsOneWidget);
    expect(find.text(en.financesThisMonth), findsOneWidget);
    Finder row(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(Text),
    );
    String said(String key) =>
        [for (final text in tester.widgetList<Text>(row(key))) text.data ?? '']
            .join(' ');
    expect(said('finances-in-EUR'), '${en.financesIn} 2000.00 EUR');
    expect(said('finances-out-EUR'), '${en.financesOut} -85.00 EUR');
    expect(said('finances-left-EUR'), '${en.financesLeft} 1915.00 EUR');
    expect(said('finances-out-CHF'), '${en.financesOut} -7.00 CHF');
    // The 3 most, a built-in one by its name; the least left out.
    expect(
      said('finances-spent-EUR-oldbrainfix.food'),
      '${en.categoryFood} -50.00 EUR',
    );
    expect(said('finances-spent-EUR-Bus'), 'Bus -20.00 EUR');
    expect(said('finances-spent-EUR-Toys'), 'Toys -10.00 EUR');
    expect(
      find.byKey(const ValueKey('finances-spent-EUR-Gifts')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('finances-spent-CHF-')), findsNothing);
  });

  testWidgets('its search finds Accounts only, ✕ and All list them all '
      'again; This month stays all of them', (tester) async {
    final giro = account('Giro');
    account('Savings');
    Notes(store).capture('Savings plan');
    AccountNotes(store).add(giro, date: Day.of(DateTime.now()), amount: 100);
    await start(tester);
    final field = find.descendant(
      of: find.byKey(const ValueKey('finances-search')),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'Savings');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(card('Savings'), findsOneWidget);
    expect(card('Giro'), findsNothing);
    expect(card('plan'), findsNothing);
    expect(find.byKey(const ValueKey('finances-in-EUR')), findsOneWidget);

    await tap(tester, find.byTooltip(en.clearSearch));
    expect(card('Giro'), findsOneWidget);

    await tester.enterText(field, 'Nobody');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text(en.financesNothingFound), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('finances-all')));
    expect(card('Giro'), findsOneWidget);
    expect(card('Savings'), findsOneWidget);
  });

  testWidgets("a closed locked Area's Accounts stay out, of This month too", (
    tester,
  ) async {
    final places = Places(store);
    final secret = places.addArea('Secret');
    store.setPin('1234', iterations: 10);
    store.setAreaLocked(secret.id, true);
    account('Giro');
    final hidden = account('Hidden', currency: 'CHF', place: secret.id);
    AccountNotes(store).add(hidden, date: Day.of(DateTime.now()), amount: -100);
    await start(tester);
    expect(card('Giro'), findsOneWidget);
    expect(card('Hidden'), findsNothing);
    expect(find.byKey(const ValueKey('finances-out-CHF')), findsNothing);
  });

  testWidgets('with none it says how to get some and shows no card', (
    tester,
  ) async {
    await start(tester);
    expect(find.text(en.financesNoneYet), findsOneWidget);
    expect(find.byKey(const ValueKey('finances-this-month')), findsNothing);
    // Nothing to import into.
    expect(
      find.byKey(const ValueKey('finances-import-statement')),
      findsNothing,
    );
  });

  testWidgets('its actions are Import statement, Categories, Payee rules and '
      'New Account', (tester) async {
    account('Giro');
    await start(tester);
    for (final key in [
      'finances-import-statement',
      'finances-categories',
      'finances-payee-rules',
      'finances-new-account',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    await tap(tester, find.byKey(const ValueKey('finances-categories')));
    expect(find.byType(CategoriesScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('category-add')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('finances-payee-rules')));
    expect(find.byType(PayeeRulesScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('payee-rules-none')), findsOneWidget);
  });

  testWidgets('Import statement asks which Account while there are more '
      'than one and imports into the one picked', (tester) async {
    account('Giro');
    final cash = account('Cash');
    files.nextPicked = [
      (
        name: 'statement.csv',
        bytes: utf8.encode('Date;Amount\n2026-03-02;-12,50\n'),
        type: 'text/csv',
      ),
    ];
    await start(tester);
    await tap(tester, find.byKey(const ValueKey('finances-import-statement')));
    expect(find.text(en.financesImportInto), findsOneWidget);
    await tap(tester, find.byKey(ValueKey('finances-import-into-$cash')));
    expect(files.picks, 1);
  });

  testWidgets('New Account asks a name and a currency, makes the Account '
      'and opens it; a cancel makes nothing', (tester) async {
    await start(tester);
    final made = Notes(store).all().length;
    await tap(tester, find.byKey(const ValueKey('finances-new-account')));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Giro',
    );
    await tap(tester, find.text(en.create));
    await tap(tester, find.text(en.cancel));
    expect(Notes(store).all().length, made);

    await tap(tester, find.byKey(const ValueKey('finances-new-account')));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Giro',
    );
    await tap(tester, find.text(en.create));
    await tester.enterText(
      find.byKey(const ValueKey('account-currency')),
      'chf',
    );
    await tap(tester, find.byKey(const ValueKey('account-currency-create')));
    final ids = AccountNotes(store).accounts();
    expect(ids, hasLength(1));
    expect(AccountNotes(store).byNote(ids.single)?.currency, 'CHF');
    expect(Notes(store).byId(ids.single)?.text, 'Giro');
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  });

  testWidgets('a tap on a card opens the Account', (tester) async {
    account('Giro');
    await start(tester);
    await tap(tester, card('Giro'));
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  });

  testWidgets('Select ticks Accounts and acts on them; Merge into… is not '
      'offered', (tester) async {
    account('Giro');
    final cash = account('Cash');
    await start(tester);
    await tap(tester, find.byKey(const ValueKey('selectNotes')));
    expect(find.byKey(const ValueKey('selection-merge')), findsNothing);
    expect(find.byKey(const ValueKey('selection-file')), findsOneWidget);
    await tap(tester, find.byKey(ValueKey('select-$cash')));
    await tap(tester, find.byKey(const ValueKey('selection-trash')));
    expect(AccountNotes(store).accounts(), hasLength(1));
  });

  testWidgets('"AI reads the bank details" is off at first and its switch '
      'sets it for the person', (tester) async {
    account('Giro');
    await start(tester);
    final statements = AccountStatements(store);
    final toggle = find.byKey(const ValueKey('finances-ai-reads-details'));
    expect(find.text(en.financesAiReadsDetails), findsOneWidget);
    expect(find.text(en.financesAiReadsDetailsDetail), findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(statements.aiReadsDetails, isFalse);

    await tap(tester, toggle);
    expect(statements.aiReadsDetails, isTrue);
    expect(tester.widget<Switch>(toggle).value, isTrue);

    await tap(tester, toggle);
    expect(statements.aiReadsDetails, isFalse);
    expect(tester.widget<Switch>(toggle).value, isFalse);
  });
}
