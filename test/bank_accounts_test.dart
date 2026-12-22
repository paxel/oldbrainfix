import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/bank_accounts_view.dart';
import 'package:oldbrainfix/src/card_glance.dart';
import 'package:oldbrainfix/src/finances_screen.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/relations_view.dart';
import 'package:oldbrainfix/src/transaction_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';
import 'fake_alarms.dart';
import 'reveal.dart';

/// A Person's bank accounts on the phone (obf-1363, ADR 0092): "Add bank
/// account…" makes an Account the Person holds, its holder ready with the
/// Person's name, a wrong IBAN marked and kept; the Person lists it with
/// its IBAN in groups of four and a copy button; the Account shows its
/// bank details and the switch Mine, which takes it into Finances and out
/// again; its card names who holds it; the Relation reads Holds and Held
/// by.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late AccountNotes accounts;
  late PersonNotes persons;

  const iban = 'DE89370400440532013000';
  const grouped = 'DE89 3704 0044 0532 0130 00';

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 6, 8))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    places = Places(store);
    accounts = AccountNotes(store);
    persons = PersonNotes(store);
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

  /// What is put on the plain clipboard.
  List<String?> clipboard(WidgetTester tester) {
    final copied = <String?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String?);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return copied;
  }

  /// The text of the field keyed [name].
  String fieldText(WidgetTester tester, String name) =>
      tester.widget<TextField>(key(name)).controller!.text;

  testWidgets('Add bank account… makes an Account the Person holds, its '
      'holder ready with its name, a wrong IBAN marked and kept', (
    tester,
  ) async {
    final anna = persons.add('Anna Weber');
    await edit(tester, anna);
    await tap(tester, key('person-add-bank-account'));
    expect(find.text('New bank account'), findsOneWidget);
    expect(fieldText(tester, 'bank-account-holder'), 'Anna Weber');

    await type(tester, 'bank-account-bank', 'Sparkasse');
    // One digit off: marked as typed, never refused.
    await type(tester, 'bank-account-iban', 'de89 3704 0044 0532 0130 01');
    expect(
      find.text('Check this IBAN: its check digits do not match.'),
      findsOneWidget,
    );
    await type(tester, 'bank-account-bic', 'cobadeffxxx');
    await tap(tester, key('bank-account-save'));

    final held = accounts.accountsHeldBy(anna);
    expect(held, hasLength(1));
    final account = held.single.account;
    expect(held.single.note.text, 'Sparkasse');
    expect(account.iban, 'DE89370400440532013001');
    expect(account.ibanValid, isFalse);
    expect(account.bic, 'COBADEFFXXX');
    expect(account.holder, 'Anna Weber');
    expect(account.isMine, isFalse);
    expect(account.currency, isNull);
    expect(accounts.accounts(), isNot(contains(held.single.note.id)));

    // The Person lists it with its IBAN in groups of four, marked.
    final id = held.single.note.id;
    expect(key('bank-account-$id'), findsOneWidget);
    expect(
      find.descendant(
        of: key('bank-account-$id'),
        matching: find.text('DE89 3704 0044 0532 0130 01'),
      ),
      findsOneWidget,
    );
    expect(key('bank-account-$id-iban-invalid'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('New bank account makes nothing while every field is empty, '
      'and nothing on Cancel', (tester) async {
    final anna = persons.add('Anna Weber');
    await edit(tester, anna);
    await tap(tester, key('person-add-bank-account'));
    await type(tester, 'bank-account-holder', '');
    await tap(tester, key('bank-account-save'));
    expect(find.text('Type an IBAN, a BIC, a holder or a bank.'), findsOne);
    expect(accounts.accountsHeldBy(anna), isEmpty);

    // Typing takes the answer away.
    await type(tester, 'bank-account-bic', 'C');
    expect(find.text('Type an IBAN, a BIC, a holder or a bank.'), findsNothing);
    await tap(tester, find.text('Cancel'));
    expect(accounts.accountsHeldBy(anna), isEmpty);
    expect(accounts.allAccounts(), isEmpty);
  });

  testWidgets('the copy button copies the IBAN without spaces and turns '
      'into a tick; a tap on the row opens the Account', (tester) async {
    final copied = clipboard(tester);
    final anna = persons.add('Anna Weber');
    final id = accounts.addBankAccount(
      anna,
      name: 'Sparkasse',
      iban: grouped,
      bic: 'COBADEFFXXX',
      holder: 'Anna Weber',
    );
    await edit(tester, anna);
    final row = key('bank-account-$id');
    if (row.evaluate().isEmpty) await reveal(tester, row);
    expect(
      find.descendant(of: row, matching: find.text(grouped)),
      findsOneWidget,
    );
    // A right IBAN is not marked.
    expect(key('bank-account-$id-iban-invalid'), findsNothing);

    await tap(tester, key('bank-account-$id-iban-copy'));
    expect(copied, [iban]);
    expect(find.byTooltip('IBAN copied'), findsOneWidget);

    await tap(tester, find.text('Sparkasse').first);
    expect(key('account-details'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an Account shows its bank details and who holds it; the '
      'pencil changes them', (tester) async {
    final anna = persons.add('Anna Weber');
    final id = accounts.addBankAccount(
      anna,
      name: 'Sparkasse',
      iban: iban,
      holder: 'Anna Weber',
    );
    await edit(tester, id);
    expect(
      find.descendant(of: key('account-details'), matching: find.text(grouped)),
      findsOneWidget,
    );
    expect(tester.widget<Text>(key('account-holder')).data, 'Anna Weber');
    expect(
      tester.widget<Text>(key('account-held-by')).data,
      'Held by Anna '
      'Weber',
    );
    // Not the person's own: no total of their money here.
    expect(key('account-all'), findsNothing);
    expect(tester.widget<Switch>(key('account-mine')).value, isFalse);

    await tap(tester, key('account-details-edit'));
    expect(fieldText(tester, 'bank-account-iban'), grouped);
    expect(key('bank-account-bank'), findsNothing);
    await type(tester, 'bank-account-bic', 'cobadeffxxx');
    await type(tester, 'bank-account-holder', '');
    await tap(tester, key('bank-account-save'));
    final account = accounts.byNote(id)!;
    expect(account.bic, 'COBADEFFXXX');
    expect(account.holder, isNull);
    expect(account.iban, iban);
    expect(tester.widget<Text>(key('account-bic')).data, 'COBADEFFXXX');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mine on takes a held Account into Finances, asking its '
      'currency once; off takes it out again', (tester) async {
    final anna = persons.add('Anna Weber');
    final id = accounts.addBankAccount(anna, name: 'Sparkasse', iban: iban);
    await edit(tester, id);
    await tap(tester, key('account-mine'));
    expect(accounts.isMine(id), isTrue);
    expect(accounts.accounts(), contains(id));
    // Its money counts now: in which currency is asked.
    await type(tester, 'account-currency', 'EUR');
    await tap(tester, key('account-currency-create'));
    expect(accounts.byNote(id)!.currency, 'EUR');
    expect(key('account-set-currency'), findsNothing);

    await tap(tester, key('account-mine'));
    expect(accounts.isMine(id), isFalse);
    expect(accounts.accounts(), isNot(contains(id)));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an Account switched not Mine leaves the Finances page', (
    tester,
  ) async {
    final giro = notes.capture('Giro').id;
    accounts.make(giro, 'EUR');
    final cash = notes.capture('Cash').id;
    accounts.make(cash, 'EUR');
    await edit(tester, giro);
    expect(tester.widget<Switch>(key('account-mine')).value, isTrue);
    await tap(tester, key('account-mine'));
    expect(accounts.isMine(giro), isFalse);

    await tester.pumpWidget(
      OldBrainFixApp(
        key: const ValueKey('again'),
        store: store,
        alarms: FakeAlarms(),
        startOnDashboard: true,
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, key('dashboard-finances'));
    expect(find.byType(FinancesScreen), findsOneWidget);
    Finder named(String name) => find.descendant(
      of: find.byType(FinancesScreen),
      matching: find.byWidgetPredicate(
        (widget) => widget is Text && (widget.data ?? '').contains(name),
      ),
    );
    expect(named('Cash'), findsWidgets);
    expect(named('Giro'), findsNothing);
  });

  testWidgets('Add transaction on an Account without a currency asks it '
      'first; Cancel adds nothing', (tester) async {
    final anna = persons.add('Anna Weber');
    final id = accounts.addBankAccount(anna, name: 'Sparkasse', iban: iban);
    await edit(tester, id);
    await tap(tester, key('account-add-transaction'));
    expect(key('account-currency'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(find.byType(TransactionScreen), findsNothing);
    expect(accounts.byNote(id)!.currency, isNull);

    await tap(tester, key('account-add-transaction'));
    await type(tester, 'account-currency', 'chf');
    await tap(tester, key('account-currency-create'));
    expect(accounts.byNote(id)!.currency, 'CHF');
    expect(find.byType(TransactionScreen), findsOneWidget);
  });

  test('a compact card names who holds the Account', () async {
    await initializeDateFormatting();
    final t = await AppLocalizations.delegate.load(const Locale('en'));
    final anna = persons.add('Anna Weber');
    final id = accounts.addBankAccount(anna, name: 'Sparkasse', iban: iban);
    final glances = CardGlances(
      store,
      t: t,
      locale: t.localeName,
      decimal: '.',
      weekStart: DateTime.monday,
    );
    expect(glances.of(id), ['Balance 0.00', 'Held by Anna Weber']);
    // More holders are joined by commas; one without a name is left out.
    final ben = notes.byId(persons.add('Ben Weber'))!;
    final annaNote = notes.byId(anna)!;
    expect(
      accountHeldBy(t, [
        AccountHolder(annaNote, 'Anna Weber'),
        AccountHolder(ben, ''),
        AccountHolder(ben, 'Ben Weber'),
      ]),
      'Held by Anna Weber, Ben Weber',
    );
    expect(accountHeldBy(t, const []), isNull);
  });

  test('the Relation reads Holds from the Person, Held by from the '
      'Account', () async {
    final t = await AppLocalizations.delegate.load(const Locale('en'));
    final de = await AppLocalizations.delegate.load(const Locale('de'));
    expect(relationWording(t, RelationKinds.holds, outgoing: true), 'Holds');
    expect(relationWording(t, RelationKinds.holds, outgoing: false), 'Held by');
    expect(
      relationWording(de, RelationKinds.holds, outgoing: false),
      'Gehalten von',
    );
  });

  testWidgets('the Account editor lists the Person under Related as Held '
      'by', (tester) async {
    final anna = persons.add('Anna Weber');
    final id = accounts.addBankAccount(anna, name: 'Sparkasse', iban: iban);
    await edit(tester, id);
    final related = find.text('Held by: Anna Weber');
    if (related.evaluate().isEmpty) await reveal(tester, related);
    expect(related, findsOneWidget);
  });
}
