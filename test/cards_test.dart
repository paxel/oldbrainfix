import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/card_glance.dart';
import 'package:oldbrainfix/src/finances_screen.dart';
import 'package:oldbrainfix/src/login_view.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';
import 'fake_alarms.dart';
import 'reveal.dart';

/// A payment card in an Account on the phone (obf-1379, ADR 0093): "Add
/// card…" in Finances makes the person's own Account in a currency with
/// the card, a number whose check digit does not match marked and kept,
/// a number or an expiry that is none such refused; the Account's editor
/// shows the card in its section "Card", its number masked and its code
/// covered until their eyes are tapped, both copied as a password is,
/// "Expired" past its month; the pencil changes it, "Add card…" gives an
/// Account one; its compact card shows the number masked, never a secret.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late AccountNotes accounts;

  const number = '4111111111111111';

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

  Future<void> type(WidgetTester tester, String name, String text) async {
    await tester.enterText(key(name), text);
    await tester.pumpAndSettle();
  }

  void phone(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// Opens the editor of the Note [id] from the Agenda, on a phone-tall
  /// page.
  Future<void> edit(WidgetTester tester, String id) async {
    phone(tester);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, places, notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// Opens Finances from the Dashboard and taps "Add card…".
  Future<void> addCard(WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        startOnDashboard: true,
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, key('dashboard-finances'));
    expect(find.byType(FinancesScreen), findsOneWidget);
    await tap(tester, key('finances-add-card'));
    expect(find.text('New card'), findsOneWidget);
  }

  /// What the clipboard holds, the last copy last; null for nothing.
  void clipboard(WidgetTester tester, List<String?> held) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.hasStrings' => {'value': held.last != null},
        'Clipboard.getData' => held.last == null ? null : {'text': held.last},
        'Clipboard.setData' => () {
          held.add((call.arguments as Map)['text'] as String?);
          return null;
        }(),
        _ => null,
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
  }

  /// The text shown under the key [name].
  String shown(WidgetTester tester, String name) =>
      tester.widget<Text>(key(name)).data ?? '';

  /// An Account "Visa" in EUR holding the card.
  String visa({String expiry = '08/29'}) => accounts.addCard(
    'Visa',
    'EUR',
    number: number,
    expiry: expiry,
    nameOnCard: 'ANNA WEBER',
    code: '123',
  );

  testWidgets('Add card… makes the person\'s own Account in its currency '
      'holding the card, and opens it', (tester) async {
    await addCard(tester);
    final region = tester.platformDispatcher.locale.countryCode;
    expect(
      tester.widget<TextField>(key('card-dialog-currency')).controller?.text,
      region == null ? '' : AccountCurrencies.forRegion(region) ?? '',
    );
    await type(tester, 'card-dialog-name', 'Visa');
    await type(tester, 'card-dialog-currency', 'eur');
    await type(tester, 'card-dialog-number', '4111 1111 1111 1111');
    expect(
      find.text('Check this number: its check digit does not match.'),
      findsNothing,
    );
    await type(tester, 'card-dialog-expiry', '08/29');
    await type(tester, 'card-dialog-name-on-card', 'ANNA WEBER');
    await type(tester, 'card-dialog-code', '123');
    await tap(tester, key('card-dialog-save'));

    final ids = accounts.accounts();
    expect(ids, hasLength(1));
    final account = accounts.byNote(ids.single)!;
    expect(notes.byId(ids.single)?.text, 'Visa');
    expect(account.currency, 'EUR');
    expect(account.isMine, isTrue);
    expect(account.card?.number, number);
    expect(account.card?.expiry, '2029-08');
    expect(account.card?.nameOnCard, 'ANNA WEBER');
    expect(account.card?.code, '123');
    // The number never lies in the Note's text.
    expect(notes.byId(ids.single)?.text, isNot(contains('1111')));
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  });

  testWidgets('a number whose check digit does not match is marked and '
      'kept', (tester) async {
    await addCard(tester);
    await type(tester, 'card-dialog-currency', 'EUR');
    await type(tester, 'card-dialog-number', '4111 1111 1111 1112');
    expect(
      find.text('Check this number: its check digit does not match.'),
      findsOneWidget,
    );
    await tap(tester, key('card-dialog-save'));
    final ids = accounts.accounts();
    expect(ids, hasLength(1));
    expect(accounts.byNote(ids.single)?.card?.number, '4111111111111112');
    expect(accounts.byNote(ids.single)?.card?.luhnValid, isFalse);
    // Named by the number masked, never the whole of it.
    expect(notes.byId(ids.single)?.text, '•••• 1112');
  });

  testWidgets('a number that is no card number, an expiry that is no month '
      'and year, and nothing to name it by keep the dialog open', (
    tester,
  ) async {
    await addCard(tester);
    await type(tester, 'card-dialog-currency', 'EUR');
    await tap(tester, key('card-dialog-save'));
    expect(find.text('Type a card number or a name.'), findsOneWidget);
    expect(accounts.accounts(), isEmpty);

    await type(tester, 'card-dialog-number', '1234');
    await tap(tester, key('card-dialog-save'));
    expect(find.text('A card number has 12 to 19 digits.'), findsOneWidget);
    expect(accounts.accounts(), isEmpty);

    await type(tester, 'card-dialog-number', number);
    await type(tester, 'card-dialog-expiry', '13/29');
    await tap(tester, key('card-dialog-save'));
    expect(
      find.text('Type the month and year, such as 08/27.'),
      findsOneWidget,
    );
    expect(accounts.accounts(), isEmpty);

    // What was typed is still there; a right expiry saves it.
    expect(
      tester.widget<TextField>(key('card-dialog-number')).controller?.text,
      number,
    );
    await type(tester, 'card-dialog-expiry', '8/2029');
    await tap(tester, key('card-dialog-save'));
    expect(accounts.accounts(), hasLength(1));
  });

  testWidgets('the number shows masked, its eye shows it in groups of four, '
      'Copy copies its digits and takes them off after 30 seconds', (
    tester,
  ) async {
    final held = <String?>[null];
    clipboard(tester, held);
    final id = visa();
    await edit(tester, id);
    await reveal(tester, key('payment-card'));
    expect(shown(tester, 'payment-card-number'), '•••• 1111');
    expect(find.text(number), findsNothing);
    expect(key('payment-card-number-invalid'), findsNothing);

    await tap(tester, key('payment-card-number-show'));
    expect(shown(tester, 'payment-card-number'), '4111 1111 1111 1111');
    await tap(tester, key('payment-card-number-show'));
    expect(shown(tester, 'payment-card-number'), '•••• 1111');

    await tap(tester, key('payment-card-number-copy'));
    expect(held.last, number);
    expect(key('payment-card-number-copied'), findsOneWidget);
    expect(key('payment-card-code-copied'), findsNothing);
    await tester.pump(SecretClipboard.clearAfter);
    await tester.pump();
    expect(held.last, '');
    expect(key('payment-card-number-copied'), findsNothing);
  });

  testWidgets('the security code shows covered, its eye shows it, Copy '
      'copies it as a password', (tester) async {
    final held = <String?>[null];
    clipboard(tester, held);
    final id = visa();
    await edit(tester, id);
    await reveal(tester, key('payment-card'));
    expect(shown(tester, 'payment-card-code'), '••••');
    expect(find.text('123'), findsNothing);

    await tap(tester, key('payment-card-code-show'));
    expect(shown(tester, 'payment-card-code'), '123');
    await tap(tester, key('payment-card-code-show'));
    expect(shown(tester, 'payment-card-code'), '••••');

    await tap(tester, key('payment-card-code-copy'));
    expect(held.last, '123');
    expect(key('payment-card-code-copied'), findsOneWidget);
    await tester.pump(SecretClipboard.clearAfter);
    await tester.pump();
    expect(held.last, '');

    // Expiry and name are copied as they show.
    await tap(tester, key('payment-card-expiry-copy'));
    expect(held.last, '08/29');
    await tap(tester, key('payment-card-name-copy'));
    expect(held.last, 'ANNA WEBER');
  });

  testWidgets('a card past its month is marked Expired', (tester) async {
    final id = visa(expiry: '11/26');
    await edit(tester, id);
    await reveal(tester, key('payment-card'));
    expect(shown(tester, 'payment-card-expiry'), '11/26');
    expect(key('payment-card-expired'), findsOneWidget);
  });

  testWidgets('a card in its month is not expired', (tester) async {
    final id = visa(expiry: '12/26');
    await edit(tester, id);
    await reveal(tester, key('payment-card'));
    expect(key('payment-card-expired'), findsNothing);
  });

  testWidgets('the pencil changes the card; Add card… gives an Account '
      'one', (tester) async {
    final id = visa();
    final giro = notes.capture('Giro').id;
    accounts.make(giro, 'EUR');
    await edit(tester, id);
    await tap(tester, key('payment-card-edit'));
    expect(
      tester.widget<TextField>(key('card-dialog-number')).controller?.text,
      '4111 1111 1111 1111',
    );
    expect(
      tester.widget<TextField>(key('card-dialog-expiry')).controller?.text,
      '08/29',
    );
    await type(tester, 'card-dialog-expiry', '09/30');
    await type(tester, 'card-dialog-code', '456');
    await tap(tester, key('card-dialog-save'));
    expect(accounts.byNote(id)?.card?.expiry, '2030-09');
    expect(accounts.byNote(id)?.card?.code, '456');
    expect(accounts.byNote(id)?.card?.number, number);
    expect(shown(tester, 'payment-card-expiry'), '09/30');

    await tester.pumpWidget(const SizedBox());
    await edit(tester, giro);
    expect(key('payment-card-number'), findsNothing);
    await tap(tester, key('payment-card-add'));
    await type(tester, 'card-dialog-number', '5555 5555 5555 4444');
    await tap(tester, key('card-dialog-save'));
    expect(accounts.byNote(giro)?.card?.number, '5555555555554444');
    expect(shown(tester, 'payment-card-number'), '•••• 4444');
  });

  test('a compact card shows the number masked and Expired, no '
      'secret', () async {
    await initializeDateFormatting();
    final t = await AppLocalizations.delegate.load(const Locale('en'));
    final id = visa();
    final old = visa(expiry: '01/26');
    final giro = notes.capture('Giro').id;
    accounts.make(giro, 'EUR');
    final glances = CardGlances(
      store,
      t: t,
      locale: t.localeName,
      decimal: '.',
      weekStart: DateTime.monday,
    );
    expect(glances.of(id), ['Balance 0.00 EUR', '•••• 1111']);
    expect(glances.of(old), ['Balance 0.00 EUR', '•••• 1111 · Expired']);
    expect(glances.of(giro), ['Balance 0.00 EUR']);
  });
}
