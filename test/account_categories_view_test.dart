import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/transaction_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';
import 'open_settings.dart';
import 'reveal.dart';

/// The person's categories and payee rules on the phone (obf-1246, ADR
/// 0079): a Transaction's form offers the list and "Transfer", fills the
/// category from the payee's rule while it is empty and remembers it on
/// Save; the months show a category by its name shown; the Finances
/// page's Categories (obf-1283) adds, renames and removes categories,
/// says why a name is refused, and its Payee rules removes them with
/// Undo at the top.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late AccountNotes accounts;
  late AccountCategories categories;

  setUpAll(initializeDateFormatting);

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 6, 8))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    places = Places(store);
    accounts = AccountNotes(store);
    categories = AccountCategories(store);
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

  String categoryText(WidgetTester tester) =>
      tester.widget<TextField>(key('transaction-category')).controller!.text;

  bool picked(WidgetTester tester, String name) =>
      tester.widget<ChoiceChip>(key(name)).selected;

  void phoneTall(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// An Account "Wallet" in EUR, opened in the editor from the Agenda.
  Future<String> wallet(WidgetTester tester) async {
    final id = notes.capture('Wallet\nCash at hand').id;
    accounts.make(id, 'EUR');
    phoneTall(tester);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, places, notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    return id;
  }

  /// The Finances page's [action] page opened from the Dashboard
  /// (obf-1283): its Categories, or its Payee rules.
  Future<void> finances(
    WidgetTester tester, {
    String action = 'finances-categories',
  }) async {
    phoneTall(tester);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await showDashboard(tester);
    await tap(tester, key('dashboard-finances'));
    await tap(tester, key(action));
  }

  Future<void> settings(WidgetTester tester) => finances(tester);

  group("a Transaction's form", () {
    testWidgets('fills the category from the payee\'s rule while it is '
        'empty, follows the payee typed on, and keeps a category typed', (
      tester,
    ) async {
      categories.setPayeeRule('Rewe', AccountCategoryKeys.food);
      categories.setPayeeRule('Bank', AccountKeys.transferCategory);
      await wallet(tester);
      await tap(tester, key('account-add-transaction'));
      expect(find.byType(TransactionScreen), findsOneWidget);
      // The list's names and "Transfer" to pick.
      for (final value in AccountCategoryKeys.starters) {
        expect(key('transaction-category-$value'), findsOneWidget);
      }
      expect(key('transaction-transfer'), findsOneWidget);

      // Any case, any spaces around it.
      await type(tester, 'transaction-payee', ' REWE ');
      expect(categoryText(tester), 'Food');
      expect(picked(tester, 'transaction-category-oldbrainfix.food'), isTrue);
      // Typed on to a payee without a rule: the rule's category goes.
      await type(tester, 'transaction-payee', 'Rewe Markt');
      expect(categoryText(tester), '');
      // A rule giving "Transfer" picks it.
      await type(tester, 'transaction-payee', 'bank');
      expect(picked(tester, 'transaction-transfer'), isTrue);
      await type(tester, 'transaction-payee', 'Bakery');
      expect(picked(tester, 'transaction-transfer'), isFalse);

      // A category the person typed stays whatever the payee.
      await type(tester, 'transaction-category', 'Bread');
      await type(tester, 'transaction-payee', 'Rewe');
      expect(categoryText(tester), 'Bread');
      // A pick replaces it; a second tap takes it back.
      await tap(tester, key('transaction-category-oldbrainfix.rent'));
      expect(categoryText(tester), 'Rent');
      await tap(tester, key('transaction-category-oldbrainfix.rent'));
      expect(categoryText(tester), '');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Save keeps the value of a name of the list, adds a new '
        'name to the list and remembers it for the payee', (tester) async {
      final id = await wallet(tester);
      await tap(tester, key('account-add-transaction'));
      await type(tester, 'transaction-amount', '12.50');
      await type(tester, 'transaction-payee', 'Vet Miller');
      await type(tester, 'transaction-category', 'Pets');
      await tap(tester, key('transaction-save'));

      final pets = accounts.transactions(id).single;
      expect(pets.category, 'Pets');
      expect(categories.categories().last, const AccountCategory('Pets'));
      expect(categories.categoryForPayee('vet miller'), 'Pets');

      // A starter's name keeps its value; the rule follows the change.
      await tap(tester, key('account-transaction-${pets.id}'));
      expect(categoryText(tester), 'Pets');
      await type(tester, 'transaction-category', 'health');
      await tap(tester, key('transaction-save'));
      expect(
        accounts.transactionById(pets.id)!.category,
        AccountCategoryKeys.health,
      );
      expect(
        categories.categoryForPayee('Vet Miller'),
        AccountCategoryKeys.health,
      );

      // The next Transaction of the payee gets it.
      await tap(tester, key('account-add-transaction'));
      await type(tester, 'transaction-payee', 'vet miller');
      expect(categoryText(tester), 'Health');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a renamed category shows its new name on the form and in '
        'the months; one left as it opened keeps its value', (tester) async {
      categories.renameCategory(AccountCategoryKeys.food, 'Groceries');
      final id = notes.capture('Wallet').id;
      accounts.make(id, 'EUR');
      final bread = accounts.add(
        id,
        date: Day(2026, 12, 5),
        amount: -250,
        category: AccountCategoryKeys.food,
      );
      final old = accounts.add(
        id,
        date: Day(2026, 12, 4),
        amount: -100,
        category: AccountCategoryKeys.rent,
      );
      // A removed starter shows by the app's word and stays itself.
      categories.removeCategory(AccountCategoryKeys.rent);
      phoneTall(tester);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      final agenda = tester.element(find.byType(AgendaScreen));
      unawaited(openNote(agenda, notes, places, notes.byId(id)!));
      await tester.pumpAndSettle();

      expect(find.text('Groceries'), findsWidgets);
      expect(find.textContaining('oldbrainfix.'), findsNothing);
      await tap(tester, key('account-transaction-${bread.id}'));
      expect(categoryText(tester), 'Groceries');
      await tap(tester, key('transaction-save'));
      expect(
        accounts.transactionById(bread.id)!.category,
        AccountCategoryKeys.food,
      );

      await tap(tester, key('account-transaction-${old.id}'));
      expect(categoryText(tester), 'Rent');
      await type(tester, 'transaction-text', 'December');
      await tap(tester, key('transaction-save'));
      expect(
        accounts.transactionById(old.id)!.category,
        AccountCategoryKeys.rent,
      );
      // Nothing added to the list for it.
      expect(
        categories.categories().map((c) => c.value),
        isNot(contains('Rent')),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group("the Finances page's Categories and Payee rules", () {
    testWidgets('lists the starter set and "Transfer" built in, adds one, '
        'and says why a name is refused', (tester) async {
      await settings(tester);
      for (final value in AccountCategoryKeys.starters) {
        expect(key('category-$value'), findsOneWidget);
      }
      expect(
        find.descendant(
          of: key('category-transfer'),
          matching: find.text('Built in: money between your own accounts'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: key('category-transfer'),
          matching: find.byType(IconButton),
        ),
        findsNothing,
      );
      await tap(tester, key('category-add'));
      Finder save() => key('category-name-save');
      bool saves() => tester.widget<FilledButton>(save()).enabled;
      expect(saves(), isFalse);
      await type(tester, 'category-name', ' food ');
      expect(find.text('Another category already has this name.'), findsOne);
      expect(saves(), isFalse);
      await type(tester, 'category-name', 'transfer');
      expect(find.text('Another category already has this name.'), findsOne);
      await type(tester, 'category-name', 'oldbrainfix.pets');
      expect(find.text("A name can't start with “oldbrainfix.”."), findsOne);
      expect(saves(), isFalse);
      await type(tester, 'category-name', ' Pets ');
      expect(saves(), isTrue);
      await tap(tester, save());

      expect(categories.categories().last, const AccountCategory('Pets'));
      expect(key('category-Pets'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renames a category, refusing another\'s name', (tester) async {
      await settings(tester);
      await tap(tester, key('category-rename-${AccountCategoryKeys.food}'));
      final field = tester.widget<TextField>(key('category-name'));
      expect(field.controller!.text, 'Food');
      await type(tester, 'category-name', 'RENT');
      expect(find.text('Another category already has this name.'), findsOne);
      await type(tester, 'category-name', 'Groceries');
      await tap(tester, key('category-name-save'));

      expect(categories.nameOf(AccountCategoryKeys.food), 'Groceries');
      expect(
        find.descendant(
          of: key('category-${AccountCategoryKeys.food}'),
          matching: find.text('Groceries'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('removes a category with its payee rules after asking '
        'once, and a payee rule at once with Undo', (tester) async {
      categories.setPayeeRule('Rewe', AccountCategoryKeys.food);
      categories.setPayeeRule('Landlord', AccountCategoryKeys.rent);
      await finances(tester, action: 'finances-payee-rules');
      expect(key('payee-rule-rewe'), findsOneWidget);
      expect(
        find.descendant(
          of: key('payee-rule-landlord'),
          matching: find.text('Rent'),
        ),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, key('finances-categories'));

      // Cancel keeps it.
      await tap(tester, key('category-remove-${AccountCategoryKeys.food}'));
      expect(key('category-remove-ask'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(key('category-${AccountCategoryKeys.food}'), findsOneWidget);

      await tap(tester, key('category-remove-${AccountCategoryKeys.food}'));
      await tap(tester, key('category-remove-yes'));
      expect(key('category-${AccountCategoryKeys.food}'), findsNothing);
      expect(
        categories.categories().map((c) => c.value),
        isNot(contains(AccountCategoryKeys.food)),
      );
      expect(categories.categoryForPayee('rewe'), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, key('finances-payee-rules'));
      expect(key('payee-rule-rewe'), findsNothing);

      await tap(tester, key('payee-rule-remove-landlord'));
      expect(categories.categoryForPayee('landlord'), isNull);
      expect(key('payee-rules-none'), findsOneWidget);
      await tap(tester, find.text('Payee rule removed'));
      expect(categories.categoryForPayee('landlord'), AccountCategoryKeys.rent);
      expect(key('payee-rule-landlord'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('in German', () {
    void german(WidgetTester tester) {
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    }

    testWidgets('the form takes the app\'s words for built-in categories', (
      tester,
    ) async {
      german(tester);
      final id = await wallet(tester);
      await tap(tester, key('account-add-transaction'));
      expect(
        find.descendant(
          of: key('transaction-category-${AccountCategoryKeys.food}'),
          matching: find.text('Lebensmittel'),
        ),
        findsOneWidget,
      );
      await type(tester, 'transaction-amount', '3');
      await type(tester, 'transaction-payee', 'Bäcker');
      await type(tester, 'transaction-category', 'lebensmittel');
      await tap(tester, key('transaction-save'));
      expect(
        accounts.transactions(id).single.category,
        AccountCategoryKeys.food,
      );
      expect(categories.categoryForPayee('bäcker'), AccountCategoryKeys.food);

      await tap(tester, key('account-add-transaction'));
      await type(tester, 'transaction-amount', '5');
      await type(tester, 'transaction-category', 'Umbuchung');
      await tap(tester, key('transaction-save'));
      expect(
        accounts.transactions(id).map((t) => t.category),
        contains(AccountKeys.transferCategory),
      );
      expect(
        categories.categories().map((c) => c.value),
        isNot(contains('Umbuchung')),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Categories show the app\'s words and refuse them as names', (
      tester,
    ) async {
      german(tester);
      await settings(tester);
      expect(
        find.descendant(
          of: key('category-${AccountCategoryKeys.rent}'),
          matching: find.text('Miete'),
        ),
        findsOneWidget,
      );
      await tap(tester, key('category-add'));
      await type(tester, 'category-name', 'miete');
      expect(
        find.text('Diesen Namen hat schon eine andere Kategorie.'),
        findsOne,
      );
      await type(tester, 'category-name', 'umbuchung');
      expect(
        find.text('Diesen Namen hat schon eine andere Kategorie.'),
        findsOne,
      );
      expect(
        tester.widget<FilledButton>(key('category-name-save')).enabled,
        isFalse,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
