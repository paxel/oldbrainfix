import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/passkey_platform.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'open_settings.dart';

Map<String, Object?> wire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

/// The phone as a passkey provider (obf-1198): Settings' row "Passwords
/// and passkeys" (obf-1215) says from Android 14 on whether it is on and
/// opens Android's list of providers. The provider's engine
/// lists a site's passkeys, signs and makes them for a browser's origin
/// that fits the site, and refuses with a reason whenever it cannot.
void main() {
  final now = DateTime.utc(2026, 12, 3, 9);
  late Store store;

  setUp(() {
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  /// The Logins of [store].
  List<Login> logins() => [
    for (final note in Notes(store).all()) ?Logins(store).byNote(note.id),
  ];

  group('the Settings row', () {
    late bool supported;
    late String state;
    late List<String> calls;

    void mockChannel() {
      supported = true;
      state = 'off';
      calls = [];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(passkeyChannel, (call) async {
        calls.add(call.method);
        return switch (call.method) {
          'available' => supported,
          'state' => state,
          'openSettings' => true,
          _ => null,
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(passkeyChannel, null),
      );
    }

    Future<void> start(
      WidgetTester tester, {
      PasskeyPlatform passkeys = const AndroidPasskeys(),
    }) async {
      tester.view.physicalSize = const Size(2400, 3600);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        OldBrainFixApp(store: store, alarms: FakeAlarms(), passkeys: passkeys),
      );
      await tester.pumpAndSettle();
    }

    String stateLine(WidgetTester tester) =>
        tester.widget<Text>(key('passwords-state')).data!;

    testWidgets('says whether passkeys are on, and its one button opens '
        'Android\'s list of providers (obf-1215)', (tester) async {
      mockChannel();
      await start(tester);
      await openSettingsPage(tester, SettingsPage.capture);
      await tester.scrollUntilVisible(
        key('passwords'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Passwords and passkeys'), findsOneWidget);
      expect(stateLine(tester), startsWith('Passkeys off\n'));
      await tester.tap(key('passwords-open'));
      await tester.pumpAndSettle();
      expect(calls.where((c) => c == 'openSettings'), hasLength(1));
      expect(key('passwords-off'), findsNothing);

      // Turned on there, the app comes back.
      state = 'on';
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
      await tester.pumpAndSettle();
      expect(stateLine(tester), startsWith('Passkeys on\n'));
    });

    testWidgets('is not there before Android 14', (tester) async {
      mockChannel();
      supported = false;
      await start(tester);
      await openSettingsPage(tester, SettingsPage.capture);
      expect(
        find.text('Passwords and passkeys', skipOffstage: false),
        findsNothing,
      );
    });

    testWidgets('is not there without the provider, as on the iPhone', (
      tester,
    ) async {
      await start(tester, passkeys: const NoPasskeys());
      await openSettingsPage(tester, SettingsPage.capture);
      expect(
        find.text('Passwords and passkeys', skipOffstage: false),
        findsNothing,
      );
    });
  });

  group('a step of the provider', () {
    const origin = 'https://example.com';
    final hash = Uint8List.fromList(List.generate(32, (i) => i));
    final createJson = jsonEncode({
      'rp': {'id': 'example.com', 'name': 'Example'},
      'user': {'id': 'AQ', 'name': 'emil', 'displayName': 'Emil'},
      'challenge': 'AAEC',
      'pubKeyCredParams': [
        {'type': 'public-key', 'alg': -7},
      ],
    });
    String getJson([List<String> allowed = const []]) => jsonEncode({
      'rpId': 'example.com',
      'challenge': 'AAEC',
      'allowCredentials': [
        for (final id in allowed) {'type': 'public-key', 'id': id},
      ],
    });

    Map<String, Object?> create({String from = origin, Store? on}) =>
        passkeyAnswer(on ?? store, {
          'step': 'create',
          'json': createJson,
          'origin': from,
          'clientDataHash': hash,
        });

    test('makes a passkey into a Login, lists it for the site and signs '
        'with it', () {
      final made = create();
      final registration =
          jsonDecode(made['response'] as String) as Map<String, Object?>;
      final id = registration['id'] as String;
      final login = logins().single;
      expect(login.username, 'emil');
      expect(login.passkeys, [id]);

      final offers = passkeyAnswer(store, {
        'step': 'offers',
        'json': getJson(),
        'origin': origin,
      });
      expect(offers['offers'], [
        {
          'credentialId': id,
          'name': 'example.com',
          'userName': 'emil',
          'userDisplayName': 'Emil',
        },
      ]);
      // Android may leave out who asks while listing; signing needs it.
      expect(
        (passkeyAnswer(store, {
                  'step': 'offers',
                  'json': getJson(),
                  'origin': null,
                })['offers']
                as List)
            .length,
        1,
      );

      final signed = passkeyAnswer(store, {
        'step': 'sign',
        'json': getJson([id]),
        'origin': 'https://login.example.com',
        'clientDataHash': hash,
        'credentialId': id,
      });
      final assertion =
          jsonDecode(signed['response'] as String) as Map<String, Object?>;
      expect(assertion['id'], id);
      expect((assertion['response'] as Map)['clientDataJSON'], 'e30');
    });

    test('refuses an origin that is no https address of the site', () {
      for (final from in [
        'http://example.com',
        'https://example.org',
        'https://badexample.com',
        'android:apk-key-hash:abc',
      ]) {
        expect(create(from: from), {'refused': 'origin'}, reason: from);
      }
      expect(logins(), isEmpty);
      expect(passkeyOriginFits('https://WWW.Example.com', 'example.com'), true);
      expect(
        passkeyOriginFits('https://example.com:8443', 'example.com'),
        true,
      );
    });

    test('refuses without the browser\'s clientDataHash, and signs with '
        'no passkey it does not hold', () {
      expect(
        passkeyAnswer(store, {
          'step': 'create',
          'json': createJson,
          'origin': origin,
        }),
        {'refused': 'failed'},
      );
      final id = (jsonDecode(create()['response'] as String) as Map)['id'];
      expect(
        passkeyAnswer(store, {
          'step': 'sign',
          'json': getJson(),
          'origin': origin,
          'clientDataHash': hash,
          'credentialId': 'AAAAAAAAAAAAAAAAAAAAAA',
        }),
        {'refused': 'none'},
      );
      expect(
        passkeyAnswer(store, {
          'step': 'sign',
          'json': getJson(),
          'origin': origin,
          'credentialId': id,
        }),
        {'refused': 'failed'},
      );
    });

    test('says when the site holds a passkey here already', () {
      final id = (jsonDecode(create()['response'] as String) as Map)['id'];
      final excluding = jsonEncode({
        ...jsonDecode(createJson) as Map<String, Object?>,
        'excludeCredentials': [
          {'type': 'public-key', 'id': id},
        ],
      });
      expect(
        passkeyAnswer(store, {
          'step': 'create',
          'json': excluding,
          'origin': origin,
          'clientDataHash': hash,
        }),
        {'refused': 'excluded'},
      );
    });

    test('says when the Login that matches is someone else\'s', () {
      store
        ..applyProfileDefaults(name: 'Desk')
        ..renameOwnProfile('Ann');
      final ben = Store.inMemory(clock: () => now)
        ..applyProfileDefaults(name: 'Pixel')
        ..renameOwnProfile('Ben');
      addTearDown(ben.close);
      final house = Places(store).addArea('Household');
      final id = Notes(store).capture('Example', place: house.id).id;
      Logins(store)
        ..make(id)
        ..setUsername(id, 'emil')
        ..setAddresses(id, ['https://example.com']);
      final area = store.share(house.id);
      // Ann's computer invites Ben's phone as a Member.
      final done = answerSync(
        store,
        wire(
          syncRequest(
            ben,
            store.versionVector(),
            name: 'Phone',
            hostDevice: store.deviceId,
            invited: true,
          ),
        ),
        name: 'Desk',
        inviting: Invite(area, role: AreaRole.member),
      )!;
      applyAnswer(ben, wire(done.answer), shared: true);
      expect(Logins(ben).byNote(id), isNotNull);
      expect(create(on: ben), {'refused': 'readOnly'});
    });

    group('over the channel', () {
      const channel = MethodChannel('test/passkeys');
      late Map<String, Object?>? request;
      late Map<Object?, Object?>? answered;

      setUp(() {
        TestWidgetsFlutterBinding.ensureInitialized();
        request = {
          'step': 'create',
          'json': createJson,
          'origin': origin,
          'clientDataHash': hash,
        };
        answered = null;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'request') return request;
          if (call.method == 'answer') answered = call.arguments as Map?;
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      });

      test('answers the step and closes the store', () async {
        final own = Store.inMemory(clock: () => now);
        await answerPasskey(open: () async => own, channel: channel);
        expect(answered?['response'], isA<String>());
        expect(() => Notes(own).all(), throwsA(anything));
      });

      test('refuses without a store, without a request and when the store '
          'fails, never as someone else\'s Login', () async {
        await answerPasskey(open: () async => null, channel: channel);
        expect(answered, {'refused': 'failed'});

        answered = null;
        await answerPasskey(
          open: () async => throw StateError('no file'),
          channel: channel,
        );
        expect(answered, {'refused': 'failed'});

        answered = null;
        request = null;
        await answerPasskey(open: () async => store, channel: channel);
        expect(answered, {'refused': 'failed'});
      });
    });
  });
}
