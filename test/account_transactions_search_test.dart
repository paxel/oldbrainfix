import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/browser.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';
import 'reveal.dart';

/// The search over an Account's Transactions on its page (obf-1362, ADR
/// 0090): a payee, a bank detail's value, a category's name and an
/// amount each narrow the list to what holds them, older ones included
/// and nothing folded; ✕ and All list every Transaction again; a search
/// that finds none says so; the balance and the months stay the whole
/// Account's.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late AccountNotes accounts;

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 6, 8))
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

  /// Opens the editor of the Note [id] from the Agenda.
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

  final search = key('account-transactions-search');

  /// Types [query] into the search and lets its pause run out.
  Future<void> searchFor(WidgetTester tester, String query) async {
    if (search.evaluate().isEmpty) await reveal(tester, search);
    await tester.ensureVisible(search);
    await tester.pumpAndSettle();
    await tester.enterText(search, query);
    await tester.pump(BrowserSearchField.pause);
    await tester.pumpAndSettle();
  }

  /// The Transactions the page lists, by id.
  List<String> listed(List<AccountTransaction> all) => [
    for (final t in all)
      if (key('account-transaction-${t.id}').evaluate().isNotEmpty) t.id,
  ];

  /// Every text shown inside the widget keyed [name].
  List<String?> textsIn(WidgetTester tester, String name) => [
    for (final text in tester.widgetList<Text>(
      find.descendant(of: key(name), matching: find.byType(Text)),
    ))
      text.data,
  ];

  testWidgets('a payee, a bank detail, a category and an amount each '
      'narrow the Transactions; ✕ and All list them all again; none found '
      'says so', (tester) async {
    final id = notes.capture('Giro\nCurrent account').id;
    accounts.make(id, 'EUR');
    // The oldest, folded under the latest five while nothing is searched.
    final salary = accounts.add(
      id,
      date: Day(2026, 11, 20),
      amount: 210000,
      payee: 'Arbeitgeber GmbH',
      category: AccountCategoryKeys.income,
      text: 'Lohn November',
    );
    final kiosk = [
      for (final day in [1, 2, 3])
        accounts.add(
          id,
          date: Day(2026, 12, day),
          amount: -100,
          payee: 'Kiosk',
        ),
    ];
    final [power] = AccountStatements(store)
        .importRows(
          id,
          StatementRows(
            kind: StatementKind.csv,
            rows: [
              StatementRow(
                date: Day.of(DateTime(2026, 12, 4)),
                amount: -5499,
                payee: 'Stadtwerke',
                reference: 'E2E-1',
                details: const [('Mandatsreferenz', 'M-4711')],
              ),
            ],
          ),
        )
        .added;
    final bakery = accounts.add(
      id,
      date: Day(2026, 12, 5),
      amount: -450,
      payee: 'Bäckerei Korn',
      category: AccountCategoryKeys.food,
      text: 'Brötchen',
    );
    final all = [
      bakery,
      accounts.transactionById(power)!,
      ...kiosk.reversed,
      salary,
    ];
    await edit(tester, id);
    expect(search, findsOneWidget);
    final balance = tester.widget<Text>(key('account-balance')).data;
    final months = textsIn(tester, 'account-months');
    // The latest five, the oldest folded.
    expect(listed(all), [for (final t in all.take(5)) t.id]);
    expect(key('account-older'), findsOneWidget);

    // A payee, found though folded, and nothing folded while searching.
    await searchFor(tester, 'arbeitgeber');
    expect(listed(all), [salary.id]);
    expect(key('account-older'), findsNothing);
    // The balance and the months stay the whole Account's.
    expect(tester.widget<Text>(key('account-balance')).data, balance);
    expect(textsIn(tester, 'account-months'), months);

    // A bank detail's value.
    await searchFor(tester, 'm-4711');
    expect(listed(all), [power]);

    // A category by the name the app shows.
    await searchFor(tester, 'Food');
    expect(listed(all), [bakery.id]);

    // An amount with either decimal sign.
    await searchFor(tester, '54,99');
    expect(listed(all), [power]);
    await searchFor(tester, '1.00');
    expect(listed(all), [for (final t in kiosk.reversed) t.id]);

    // ✕ lists them all again, the oldest folded as before.
    await tap(
      tester,
      find.descendant(of: search, matching: find.byIcon(Icons.close)),
    );
    expect(listed(all), [for (final t in all.take(5)) t.id]);
    expect(key('account-older'), findsOneWidget);

    // None found: said in place of the list.
    await searchFor(tester, 'zebra');
    expect(listed(all), isEmpty);
    expect(key('account-transactions-none'), findsOneWidget);
    expect(find.text('No transaction found'), findsOneWidget);
    expect(key('account-older'), findsNothing);

    // All empties the search.
    await tap(tester, key('account-transactions-all'));
    final field = tester.widget<TextField>(
      find.descendant(of: search, matching: find.byType(TextField)),
    );
    expect(field.controller!.text, isEmpty);
    expect(listed(all), [for (final t in all.take(5)) t.id]);
    expect(key('account-transactions-none'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an Account without Transactions shows no search', (
    tester,
  ) async {
    final id = notes.capture('Giro').id;
    accounts.make(id, 'EUR');
    await edit(tester, id);
    expect(key('account-card'), findsOneWidget);
    expect(find.text('No transactions yet.'), findsOneWidget);
    expect(search, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
