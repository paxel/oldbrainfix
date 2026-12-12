import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/account_note_view.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/card_glance.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/transaction_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';
import 'reveal.dart';
import 'open_settings.dart';

/// An Account on the phone (obf-1245, ADR 0078): the kind badge makes one
/// of a Plain Note in the currency asked for and offers no way back; its
/// page shows its balance, "All accounts" while several show, its
/// Transactions, newest first, the older folded, and its months; a
/// Transaction is added, edited and deleted on its form, the delete
/// undone at the top; a compact card shows the balance.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late AccountNotes accounts;
  var now = DateTime.utc(2026, 12, 6, 8);

  setUp(() {
    now = DateTime.utc(2026, 12, 6, 8);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    places = Places(store);
    accounts = AccountNotes(store);
  });
  tearDown(() => store.close());

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) await reveal(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String name, String text) async {
    await tester.enterText(key(name), text);
    await tester.pumpAndSettle();
  }

  /// Shows the phone's region as [region], for the currency it suggests.
  void region(WidgetTester tester, String region) {
    tester.platformDispatcher.localeTestValue = Locale('en', region);
    addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  }

  /// Opens the editor of the Note [id] from the Agenda, on a phone-tall
  /// page.
  Future<void> edit(WidgetTester tester, String id) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, places, notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// An Account "Wallet" in [currency], as the badge makes it.
  String account({String name = 'Wallet', String currency = 'EUR'}) {
    final id = notes.capture('$name\nCash at hand').id;
    accounts.make(id, currency);
    return id;
  }

  /// The text inside the widget keyed [name].
  Finder textIn(String name, String text) =>
      find.descendant(of: key(name), matching: find.text(text));

  testWidgets('the kind badge makes a Plain Note an Account in the currency '
      'typed, its region\'s at first, and offers no way back', (tester) async {
    region(tester, 'CH');
    final id = notes.capture('Wallet\nCash at hand').id;
    await edit(tester, id);
    expect(key('account-card'), findsNothing);
    await tap(tester, key('badge-kind'));
    expect(key('kind-account'), findsOneWidget);
    await tap(tester, key('kind-account'));

    // The currency of the phone's region, ready to take.
    final field = tester.widget<TextField>(key('account-currency'));
    expect(field.controller!.text, 'CHF');
    expect(field.decoration?.hintText, 'e.g. EUR');
    await type(tester, 'account-currency', 'eu');
    await tap(tester, key('account-currency-create'));
    expect(
      find.text('A currency is three letters; type one such as EUR.'),
      findsOneWidget,
    );
    expect(accounts.isAccount(id), isFalse);
    await type(tester, 'account-currency', ' eur ');
    await tap(tester, key('account-currency-create'));

    expect(accounts.isAccount(id), isTrue);
    expect(accounts.byNote(id)!.currency, 'EUR');
    expect(notes.byId(id)!.text, 'Wallet\nCash at hand');
    expect(textIn('account-card', 'Balance 0.00 EUR'), findsOneWidget);
    expect(find.text('Account'), findsWidgets);
    // An Account stays one: its badge opens nothing.
    await tap(tester, key('badge-kind'));
    expect(key('kind-plain'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Cancel on the currency leaves the Note plain', (tester) async {
    final id = notes.capture('Wallet').id;
    await edit(tester, id);
    await tap(tester, key('badge-kind'));
    await tap(tester, key('kind-account'));
    await tap(tester, find.text('Cancel'));
    expect(accounts.isAccount(id), isFalse);
    expect(key('note-text'), findsOneWidget);
  });

  testWidgets('a Transaction is added, edited, deleted and brought back by '
      'the announcement at the top', (tester) async {
    final id = account();
    await edit(tester, id);
    expect(textIn('account-card', 'No transactions yet.'), findsOneWidget);
    await tap(tester, key('account-add-transaction'));
    expect(find.byType(TransactionScreen), findsOneWidget);
    expect(find.text('New transaction'), findsOneWidget);
    // Spent first, today first.
    expect(
      tester.widget<ChoiceChip>(key('transaction-spent')).selected,
      isTrue,
    );
    expect(find.text('Sun, Dec 6, 2026'), findsOneWidget);

    // No amount: said under it, nothing saved.
    await type(tester, 'transaction-payee', 'Bakery');
    await tap(tester, key('transaction-save'));
    expect(find.text('Not an amount; type one such as 12.50.'), findsOneWidget);
    expect(accounts.transactions(id), isEmpty);
    await type(tester, 'transaction-amount', '12,5');
    await type(tester, 'transaction-category', 'Food');
    await type(tester, 'transaction-text', 'Bread and rolls');
    await tap(tester, key('transaction-save'));

    final added = accounts.transactions(id).single;
    expect(added.amount, -1250);
    expect(added.date, Day(2026, 12, 6));
    expect(added.payee, 'Bakery');
    // The starter set's name keeps its value (obf-1246).
    expect(added.category, AccountCategoryKeys.food);
    expect(added.text, 'Bread and rolls');
    expect(textIn('account-card', 'Balance -12.50 EUR'), findsOneWidget);
    final row = 'account-transaction-${added.id}';
    expect(textIn(row, 'Bakery'), findsOneWidget);
    expect(textIn(row, '-12.50 EUR'), findsOneWidget);

    // Received and a transfer.
    await tap(tester, key(row));
    expect(find.text('Transaction'), findsWidgets);
    expect(
      tester.widget<TextField>(key('transaction-amount')).controller!.text,
      '12.50',
    );
    await tap(tester, key('transaction-received'));
    await tap(tester, key('transaction-transfer'));
    await tap(tester, key('transaction-save'));
    final edited = accounts.transactionById(added.id)!;
    expect(edited.amount, 1250);
    expect(edited.isTransfer, isTrue);
    expect(textIn(row, '+12.50 EUR'), findsOneWidget);
    expect(textIn('account-card', 'Balance 12.50 EUR'), findsOneWidget);
    // The transfer shows by its name, never its key.
    expect(find.textContaining('oldbrainfix.transfer'), findsNothing);

    await tap(tester, key(row));
    await tap(tester, key('transaction-trash'));
    expect(find.byType(TransactionScreen), findsNothing);
    expect(accounts.transactions(id), isEmpty);
    expect(key(row), findsNothing);
    await tap(tester, find.text('Transaction deleted'));
    expect(accounts.transactions(id).single.id, added.id);
    expect(key(row), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the page shows the balance, the latest five Transactions, '
      'the older folded, and the latest month with its sums, the older '
      'months folded', (tester) async {
    final id = account();
    final made = <AccountTransaction>[
      accounts.add(
        id,
        date: Day(2026, 11, 20),
        amount: -2000,
        category: 'Food',
      ),
      accounts.add(id, date: Day(2026, 12, 1), amount: 300000),
      accounts.add(
        id,
        date: Day(2026, 12, 2),
        amount: -4550,
        payee: 'Shop',
        category: 'Food',
      ),
      accounts.add(
        id,
        date: Day(2026, 12, 3),
        amount: -10000,
        category: AccountKeys.transferCategory,
      ),
      accounts.add(id, date: Day(2026, 12, 4), amount: -100, category: 'Food'),
      accounts.add(id, date: Day(2026, 12, 5), amount: -100, category: 'Food'),
      accounts.add(id, date: Day(2026, 12, 6), amount: -100, category: 'Food'),
    ];
    await edit(tester, id);
    expect(textIn('account-card', 'Balance 2831.50 EUR'), findsOneWidget);
    // One Account: no "All accounts".
    expect(key('account-all'), findsNothing);

    // The latest five, the two older folded.
    for (final t in made.skip(2)) {
      expect(key('account-transaction-${t.id}'), findsOneWidget);
    }
    for (final t in made.take(2)) {
      expect(key('account-transaction-${t.id}'), findsNothing);
    }
    expect(textIn('account-older', '2 older transactions'), findsOneWidget);
    await tap(tester, key('account-older'));
    expect(key('account-transaction-${made.first.id}'), findsOneWidget);
    expect(store.localSetting(accountTransactionsShownSetting(id)), 'true');
    // A row without a payee shows its category, the transfer by name.
    expect(
      textIn('account-transaction-${made[3].id}', 'Transfer'),
      findsOneWidget,
    );

    // December: income and spending without the transfer, every category.
    expect(textIn('account-month-2026-12', 'December 2026'), findsOneWidget);
    expect(textIn('account-income-2026-12', '3000.00 EUR'), findsOneWidget);
    expect(textIn('account-spending-2026-12', '-48.50 EUR'), findsOneWidget);
    expect(textIn('account-category-2026-12-', 'No category'), findsOneWidget);
    expect(textIn('account-category-2026-12-Food', '-48.50 EUR'), findsOne);
    expect(
      textIn(
        'account-category-2026-12-${AccountKeys.transferCategory}',
        'Transfer',
      ),
      findsOneWidget,
    );
    // November folded under "Older months".
    expect(key('account-month-2026-11'), findsNothing);
    await tap(tester, key('account-older-months'));
    expect(textIn('account-month-2026-11', 'November 2026'), findsOneWidget);
    expect(textIn('account-spending-2026-11', '-20.00 EUR'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with several Accounts the page shows "All accounts" per '
      'currency, without those of a closed locked Area', (tester) async {
    final wallet = account();
    final savings = account(name: 'Savings', currency: 'EUR');
    final swiss = account(name: 'Swiss', currency: 'CHF');
    final vault = places.addArea('Vault');
    final hidden = notes.capture('Hidden', place: vault.id).id;
    accounts.make(hidden, 'USD');
    store
      ..setPin('1357', iterations: 10)
      ..setAreaLocked(vault.id, true);
    accounts
      ..add(wallet, date: Day(2026, 12, 1), amount: 123450)
      ..add(savings, date: Day(2026, 12, 1), amount: 100)
      ..add(swiss, date: Day(2026, 12, 1), amount: 8000)
      ..add(hidden, date: Day(2026, 12, 1), amount: 999);
    await edit(tester, wallet);
    expect(
      textIn('account-all', 'All accounts: 80.00 CHF · 1235.50 EUR'),
      findsOneWidget,
    );
    expect(find.textContaining('USD'), findsNothing);
    // Right under the balance.
    expect(
      tester.getTopLeft(key('account-all')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(key('account-balance')).dy),
    );
    expect(
      tester.getTopLeft(key('account-add-transaction')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(key('account-all')).dy),
    );
  });

  testWidgets('Back saves a change of the form as Save does; a new one '
      'left as it opened writes nothing', (tester) async {
    final id = account();
    final spent = accounts.add(id, date: Day(2026, 12, 1), amount: -500);
    final moved = accounts.add(id, date: Day(2026, 12, 2), amount: -700);
    await edit(tester, id);
    // Only Received.
    await tap(tester, key('account-transaction-${spent.id}'));
    await tap(tester, key('transaction-received'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(accounts.transactionById(spent.id)!.amount, 500);
    // Only the transfer.
    await tap(tester, key('account-transaction-${moved.id}'));
    await tap(tester, key('transaction-transfer'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(accounts.transactionById(moved.id)!.isTransfer, isTrue);
    // A new one left untouched.
    await tap(tester, key('account-add-transaction'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(accounts.transactions(id), hasLength(2));
    // A new one with an amount.
    await tap(tester, key('account-add-transaction'));
    await type(tester, 'transaction-amount', '3');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TransactionScreen), findsNothing);
    expect(accounts.transactions(id).first.amount, -300);
  });

  testWidgets('the detailed card of a list shows the balance and "Add '
      'transaction", never "All accounts"', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final id = account();
    account(name: 'Swiss', currency: 'CHF');
    accounts.add(id, date: Day(2026, 12, 1), amount: 123450, payee: 'Work');
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
    expect(find.text('Balance 1234.50 EUR'), findsOneWidget);
    expect(find.text('Balance 0.00 CHF'), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);
    expect(key('account-add-transaction'), findsNWidgets(2));
    expect(key('account-all'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('a compact card glances at the balance with its currency', () async {
    await initializeDateFormatting();
    final t = await AppLocalizations.delegate.load(const Locale('en'));
    final de = await AppLocalizations.delegate.load(const Locale('de'));
    final id = account();
    accounts.add(id, date: Day(2026, 12, 1), amount: 123450);
    CardGlances glances(AppLocalizations t, String decimal) => CardGlances(
      store,
      t: t,
      locale: t.localeName,
      decimal: decimal,
      weekStart: DateTime.monday,
    );
    expect(glances(t, '.').of(id), ['Balance 1234.50 EUR']);
    expect(glances(de, ',').of(id), ['Kontostand 1234,50 EUR']);
    expect(glances(t, '.').of(id, kind: NoteKind.account), [
      'Balance 1234.50 EUR',
    ]);
    // Without a currency, no code.
    expect(accountAmount(-5, null, '.'), '-0.05');
    expect(accountAmount(1200, 'JPY', '.'), '1200 JPY');
  });
}
