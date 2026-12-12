import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/pack_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'bundle_test.dart' show FakeBundles;
import 'open_settings.dart';

/// An export of a Login asks once whether its password and one-time code
/// go along (obf-1200, ADR 0064), "No" picked at the start: without them
/// it keeps its name, username and addresses. An export without a Login
/// asks nothing.
void main() {
  var now = DateTime.utc(2026, 12, 3, 8);
  late Store store;
  late Notes notes;
  late Area health;
  late Directory dir;
  late FakeBundles files;

  const without = 'Bank\nuser: emil\nhttps://bank.example\nGiro';
  const whole =
      'Bank\nuser: emil\npass: geheim\n'
      'otp: otpauth://totp/Bank?secret=JBSWY3DP\nhttps://bank.example\nGiro';

  setUp(() {
    now = DateTime.utc(2026, 12, 3, 8);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true
      ..applyProfileDefaults(name: 'Ben');
    notes = Notes(store);
    health = Places(store).addArea('Health');
    dir = Directory.systemTemp.createTempSync('login_exports_');
    files = FakeBundles(dir);
    packWork = <R>(work) async => work();
  });
  tearDown(() {
    packWork = Isolate.run;
    store.close();
    dir.deleteSync(recursive: true);
  });

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The app on the browser, and on All Notes unless [all] is false.
  Future<void> start(WidgetTester tester, {bool all = true}) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store, bundles: files));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    if (all) await tap(tester, find.byTooltip('All Notes'));
  }

  /// A Login of a bank with a password and a one-time code, in Health.
  String bank() {
    final id = notes
        .capture(
          'Bank\nuser: emil\npass: geheim\nhttps://bank.example\n'
          'otpauth://totp/Bank?secret=JBSWY3DP\nGiro',
          place: health.id,
        )
        .id;
    Logins(store).make(id);
    return id;
  }

  /// The card's ⋮ ▸ Share ▸ [entry].
  Future<void> fromTheCard(WidgetTester tester, String entry) async {
    await tap(tester, key('note-menu'));
    await tap(tester, key('note-group-share'));
    await tap(tester, key(entry));
  }

  /// The texts put on the clipboard.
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

  /// The texts of the records of the one AXT file shared.
  Future<List<String>> axtTexts(WidgetTester tester) async {
    final bytes = File(files.shared.single).readAsBytesSync();
    final reader = Store.inMemory();
    addTearDown(reader.close);
    final file = await tester.runAsync(
      () => AxtFiles(reader).read(bytes, wallClock: (utc) => utc),
    );
    return [for (final record in file!.taken) record.draft!.text];
  }

  group('Copy text of a Login', () {
    testWidgets('asks, No picked at the start, and leaves the secrets out', (
      tester,
    ) async {
      final copied = clipboard(tester);
      bank();
      await start(tester);
      await fromTheCard(tester, 'note-copy');

      expect(key('login-secrets'), findsOneWidget);
      expect(
        find.text('Include the password and one-time code of 1 Login?'),
        findsOneWidget,
      );
      expect(
        tester.widget<FilledButton>(key('login-secrets-no')).autofocus,
        isTrue,
      );
      expect(copied, isEmpty, reason: 'nothing before the answer');
      await tap(tester, key('login-secrets-no'));
      expect(copied, [without]);
    });

    testWidgets('Include them puts them in', (tester) async {
      final copied = clipboard(tester);
      bank();
      await start(tester);
      await fromTheCard(tester, 'note-copy');
      await tap(tester, key('login-secrets-include'));
      expect(copied, [whole]);
    });

    testWidgets('left without an answer copies nothing', (tester) async {
      final copied = clipboard(tester);
      bank();
      await start(tester);
      await fromTheCard(tester, 'note-copy');
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(key('login-secrets'), findsNothing);
      expect(copied, isEmpty);
    });

    testWidgets('of a Plain Note asks nothing', (tester) async {
      final copied = clipboard(tester);
      notes.capture('Milk', place: health.id);
      await start(tester);
      await fromTheCard(tester, 'note-copy');
      expect(key('login-secrets'), findsNothing);
      expect(copied, ['Milk']);
    });
  });

  testWidgets('Share to an app asks and hands the Login along without its '
      'secrets', (tester) async {
    bank();
    await start(tester);
    await fromTheCard(tester, 'note-share');
    expect(files.texts, isEmpty);
    await tap(tester, key('login-secrets-no'));
    expect(files.texts.single.text, without);
  });

  group('Export as AXT file…', () {
    testWidgets('asks; No keeps the username and addresses', (tester) async {
      bank();
      await start(tester);
      await fromTheCard(tester, 'note-axt');
      expect(files.shared, isEmpty);
      await tap(tester, key('login-secrets-no'));
      expect(await axtTexts(tester), [without]);
    });

    testWidgets('Include them puts the secrets in', (tester) async {
      bank();
      await start(tester);
      await fromTheCard(tester, 'note-axt');
      await tap(tester, key('login-secrets-include'));
      expect(await axtTexts(tester), [whole]);
    });

    testWidgets('of an Area with two Logins asks once, for both', (
      tester,
    ) async {
      bank();
      final shop = notes
          .capture('Shop\nuser: ann\npass: x', place: health.id)
          .id;
      Logins(store).make(shop);
      notes.capture('Milk', place: health.id);
      await start(tester, all: false);
      await tap(tester, key('area-menu-${health.id}'));
      await tap(tester, key('area-export-${health.id}'));
      await tap(tester, key('area-axt-${health.id}'));
      expect(
        find.text('Include the passwords and one-time codes of 2 Logins?'),
        findsOneWidget,
      );
      await tap(tester, key('login-secrets-no'));
      expect(key('login-secrets'), findsNothing);
      expect(
        await axtTexts(tester),
        unorderedEquals([without, 'Shop\nuser: ann', 'Milk']),
      );
    });

    testWidgets('of a Plain Note asks nothing', (tester) async {
      notes.capture('Bike lock code', place: health.id);
      await start(tester);
      await fromTheCard(tester, 'note-axt');
      expect(key('login-secrets'), findsNothing);
      expect(await axtTexts(tester), ['Bike lock code']);
    });
  });

  group('Export as Pack…', () {
    /// The payload of the one Pack shared.
    String payload() =>
        (jsonDecode(File(files.shared.single).readAsStringSync())
                as Map<String, Object?>)['pack']!
            as String;

    testWidgets('asks before the tree; No leaves the secrets out', (
      tester,
    ) async {
      bank();
      await start(tester);
      await fromTheCard(tester, 'note-pack');
      expect(find.byType(PackExportScreen), findsNothing);
      await tap(tester, key('login-secrets-no'));
      expect(find.byType(PackExportScreen), findsOneWidget);
      await tap(tester, key('pack-share'));
      final sent = payload();
      expect(
        sent,
        contains(
          '"login":{"addresses":["https://bank.example"],'
          '"username":"emil"}',
        ),
      );
      expect(sent, isNot(contains('geheim')));
    });

    testWidgets('Include them puts them in', (tester) async {
      bank();
      await start(tester);
      await fromTheCard(tester, 'note-pack');
      await tap(tester, key('login-secrets-include'));
      await tap(tester, key('pack-share'));
      expect(payload(), contains('"password":"geheim"'));
      expect(payload(), contains('"otp":"otpauth://totp/Bank?secret='));
    });
  });

  testWidgets('Send to a person asks before whom, and No leaves the '
      'secrets out of the Sent Item', (tester) async {
    bank();
    await start(tester);
    await fromTheCard(tester, 'note-send');
    expect(key('send-note'), findsNothing, reason: 'asked first');
    await tap(tester, key('login-secrets-no'));
    await tap(tester, key('send-note'));
    final file = jsonDecode(
      File(files.shared.single).readAsStringSync(),
    ) as Map<String, Object?>;
    final item = SentItem.parse(file['item']! as String)!;
    expect(item.login?.username, 'emil');
    expect(item.login?.addresses, ['https://bank.example']);
    expect(item.login?.password, isNull);
    expect(item.login?.oneTimeCode, isNull);
  });
}
