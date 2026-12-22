import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/autofill_platform.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'open_settings.dart';

/// Filling Logins into other apps (obf-1197): Settings' row "Passwords
/// and passkeys" (obf-1215) says whether Old Brain Fix is Android's
/// Autofill service, over the app's channel; before Android 14 it opens
/// Android's screen to make it so and turns it off; only Android has the
/// row. The fill's engine answers with the Logins of the form's
/// app or page, and with none whenever it cannot.
void main() {
  final now = DateTime.utc(2026, 11, 13, 9);
  late Store store;

  setUp(() {
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  /// What the channel answers to "state", and the methods called on it.
  late String? state;
  late List<String> calls;

  void mockChannel() {
    state = 'off';
    calls = [];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(autofillChannel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'state' => state,
        'openSettings' => true,
        'turnOff' => (state = 'off') == 'off',
        _ => null,
      };
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(autofillChannel, null),
    );
  }

  Future<void> start(
    WidgetTester tester, {
    AutofillPlatform autofill = const AndroidAutofill(),
  }) async {
    tester.view.physicalSize = const Size(2400, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(store: store, alarms: FakeAlarms(), autofill: autofill),
    );
    await tester.pumpAndSettle();
  }

  /// Settings, at the Autofill row.
  Future<void> openRow(WidgetTester tester) async {
    await openSettingsPage(tester, SettingsPage.capture);
    await tester.scrollUntilVisible(
      key('passwords'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
  }

  String stateLine(WidgetTester tester) =>
      tester.widget<Text>(key('passwords-state')).data!;

  void comeBack(WidgetTester tester) {
    for (final next in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(next);
    }
  }

  group('the first Login a save made (obf-1263)', () {
    testWidgets('the Area for passwords is offered when the app opens, '
        'once', (tester) async {
      mockChannel();
      Autofill.save(
        store,
        package: 'de.bank.app',
        username: 'emil',
        password: 'secret',
      );
      await start(tester);
      expect(key('passwords-area-offer'), findsOneWidget);
      await tester.tap(key('passwords-area-not-now'));
      await tester.pumpAndSettle();
      expect(key('passwords-area-offer'), findsNothing);
      comeBack(tester);
      await tester.pumpAndSettle();
      expect(key('passwords-area-offer'), findsNothing);
    });
  });

  group('the Settings row', () {
    testWidgets('before Android 14, off: Turn on opens Android\'s screen; '
        'coming back on, it says so and Turn off stops it (obf-1215)', (
      tester,
    ) async {
      mockChannel();
      await start(tester);
      await openRow(tester);
      expect(find.text('Passwords and passkeys'), findsOneWidget);
      expect(stateLine(tester), startsWith('Passwords off\n'));
      expect(stateLine(tester), isNot(contains('Passkeys')));
      await tester.tap(key('passwords-open'));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c == 'openSettings'), hasLength(1));

      // Picked there, the app comes back.
      state = 'on';
      comeBack(tester);
      await tester.pumpAndSettle();
      expect(stateLine(tester), startsWith('Passwords on\n'));
      expect(key('passwords-open'), findsNothing);
      await tester.tap(key('passwords-off'));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c == 'turnOff'), hasLength(1));
      expect(stateLine(tester), startsWith('Passwords off\n'));
    });

    testWidgets('is not there where the phone cannot fill', (tester) async {
      mockChannel();
      state = 'unavailable';
      await start(tester);
      await openSettingsPage(tester, SettingsPage.capture);
      expect(
        find.text('Passwords and passkeys', skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('is not there without the service, as on the iPhone', (
      tester,
    ) async {
      await start(tester, autofill: const NoAutofill());
      await openSettingsPage(tester, SettingsPage.capture);
      expect(
        find.text('Passwords and passkeys', skipOffstage: false),
        findsNothing,
      );
    });
  });

  group('the fill', () {
    const channel = MethodChannel('test/autofill');
    late Map<String, Object?>? request;
    late List<Object?>? answered;

    /// The cards answered before the Logins (obf-1379); null for none.
    late List<Object?>? cards;

    /// The methods called on the channel, in order.
    late List<String> called;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      request = {'package': 'de.bank.app', 'webDomain': null};
      answered = null;
      cards = null;
      called = [];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        called.add(call.method);
        if (call.method == 'request') return request;
        if (call.method == 'matches') answered = call.arguments as List?;
        if (call.method == 'cards') cards = call.arguments as List?;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    });

    /// A store of its own with the Login Bank for the app de.bank.app;
    /// the fill closes it.
    Store bank() {
      final fill = Store.inMemory(clock: () => now);
      final id = Notes(fill).capture('Bank').id;
      final logins = Logins(fill)..make(id);
      logins.setUsername(id, 'emil');
      logins.setPassword(id, 'secret');
      logins.setAddresses(id, ['androidapp://de.bank.app']);
      return fill;
    }

    test('answers with the Logins of the form\'s app, and closes the '
        'store', () async {
      final fill = bank();
      await answerAutofill(open: () async => fill, channel: channel);
      expect(answered, [
        {
          'name': 'Bank',
          'username': 'emil',
          'password': 'secret',
          'code': null,
        },
      ]);
      expect(() => Notes(fill).all(), throwsA(anything));
      // A form without a card's field gets no card.
      expect(called, ['request', 'matches']);
      expect(cards, isNull);
    });

    test('a payment form gets the cards first, those not expired first, '
        'and the Logins after them (obf-1379)', () async {
      request = {'package': 'de.bank.app', 'webDomain': null, 'cards': true};
      final fill = bank();
      final accounts = AccountNotes(fill);
      accounts.addCard(
        '',
        'EUR',
        number: '5555 5555 5555 4444',
        expiry: '01/26',
        nameOnCard: 'ANNA WEBER',
      );
      accounts.addCard(
        'Visa',
        'EUR',
        number: '4111 1111 1111 1111',
        expiry: '08/29',
        nameOnCard: 'ANNA WEBER',
        code: '123',
      );
      await answerAutofill(
        open: () async => fill,
        now: () => now,
        channel: channel,
      );
      expect(called, ['request', 'cards', 'matches']);
      expect(cards, [
        {
          'title': 'Visa',
          'detail': '•••• 1111 · 08/29',
          'number': '4111111111111111',
          'expiry': '08/29',
          'month': '08',
          'year': '2029',
          'nameOnCard': 'ANNA WEBER',
          'code': '123',
        },
        {
          'title': '•••• 4444',
          'detail': '01/26',
          'number': '5555555555554444',
          'expiry': '01/26',
          'month': '01',
          'year': '2026',
          'nameOnCard': 'ANNA WEBER',
          'code': null,
        },
      ]);
      expect(answered, hasLength(1));
      expect(() => Notes(fill).all(), throwsA(anything));
    });

    test('answers with none for another app, without a store, and when '
        'the store fails', () async {
      request = {'package': 'com.shop', 'webDomain': null};
      final fill = bank();
      await answerAutofill(open: () async => fill, channel: channel);
      expect(answered, isEmpty);

      answered = null;
      await answerAutofill(open: () async => null, channel: channel);
      expect(answered, isEmpty);

      answered = null;
      await answerAutofill(
        open: () async => throw StateError('no file'),
        channel: channel,
      );
      expect(answered, isEmpty);
    });
  });

  group('the save (obf-1263)', () {
    const channel = MethodChannel('test/autofill-save');
    late Map<String, Object?>? request;
    late Object? answered;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      request = {
        'package': 'de.bank.app',
        'webDomain': null,
        'username': 'emil',
        'password': 'new secret',
        'appName': 'Bank',
      };
      answered = null;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'saveRequest') return request;
        if (call.method == 'saved') answered = call.arguments;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    });

    test('saves the password into the store, answers what it did and '
        'closes the store', () async {
      final saving = Store.inMemory(clock: () => now);
      await answerAutofillSave(open: () async => saving, channel: channel);
      expect(answered, 'made');
      expect(() => Notes(saving).all(), throwsA(anything));
    });

    test('answers none without a password, a store, or when the store '
        'fails', () async {
      request = {'package': 'de.bank.app'};
      await answerAutofillSave(
        open: () async => Store.inMemory(clock: () => now),
        channel: channel,
      );
      expect(answered, 'none');

      request = {'package': 'de.bank.app', 'password': 'x'};
      answered = null;
      await answerAutofillSave(open: () async => null, channel: channel);
      expect(answered, 'none');

      answered = null;
      await answerAutofillSave(
        open: () async => throw StateError('no file'),
        channel: channel,
      );
      expect(answered, 'none');
    });

    test('ends quietly when the save gave up before it answered', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'saveRequest') return request;
        throw PlatformException(code: 'gone');
      });
      final saving = Store.inMemory(clock: () => now);
      await answerAutofillSave(open: () async => saving, channel: channel);
      // It saved and closed the store all the same.
      expect(() => Notes(saving).all(), throwsA(anything));

      // No save on the other side at all.
      await answerAutofillSave(
        open: () async => Store.inMemory(clock: () => now),
        channel: const MethodChannel('test/autofill-save-none'),
      );
    });
  });
}
