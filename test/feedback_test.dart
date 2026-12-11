import 'dart:io';
import 'dart:isolate';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/bundle_platform.dart';
import 'package:oldbrainfix/src/crash_guard.dart';
import 'package:oldbrainfix/src/feedback_screen.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix/src/pack_screen.dart'
    show packTicksWorkedOut, packWork, packWorkRuns;
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'bundle_test.dart' show FakeBundles;
import 'fake_alarms.dart';
import 'open_settings.dart';

/// Send feedback (#214): the page builds the text from the ticks, shows
/// it in the preview, and sends exactly that by mail or to the share
/// sheet, the Notes picked in the Pack's tree beside it as a Pack.
void main() {
  const facts = FeedbackFacts(
    version: '0.4.0+57',
    system: 'Android 14 (SDK 34), Google Pixel 7',
    install: 'Play',
  );

  group('where the app came from', () {
    test('Play and F-Droid by their stores, an APK by the package installer '
        'or none; unknown when the system would not say', () {
      expect(installMethodOf('com.android.vending'), 'Play');
      expect(installMethodOf('org.fdroid.fdroid'), 'F-Droid');
      expect(installMethodOf('org.fdroid.basic'), 'F-Droid');
      expect(installMethodOf(null), 'APK');
      expect(installMethodOf('com.google.android.packageinstaller'), 'APK');
      expect(installMethodOf('com.android.packageinstaller'), 'APK');
      expect(installMethodOf('com.aurora.store'), 'unknown (com.aurora.store)');
      expect(installMethodOf('com.android.vending', known: false), 'unknown');
      expect(installMethodOf(null, known: false), 'unknown');
    });
  });

  group('the facts of the phone', () {
    test('Android: its release, SDK, maker and model, the installer by '
        'its package', () {
      final facts = feedbackFactsOf({
        'installer': 'com.android.vending',
        'installerKnown': true,
        'release': '14',
        'sdk': 34,
        'manufacturer': 'Google',
        'model': 'Pixel 7',
      }, version: '0.5.0+60');
      expect(facts.version, '0.5.0+60');
      expect(facts.system, 'Android 14 (SDK 34), Google Pixel 7');
      expect(facts.install, 'Play');
    });

    test('the iPhone (#243): iOS and the model identifier, the installer '
        'as its receipt says', () {
      Map<Object?, Object?> iphone(String installer) => {
        'os': 'iOS',
        'release': '26.1',
        'manufacturer': 'Apple',
        'model': 'iPhone17,1',
        'installer': installer,
        'installerKnown': installer != 'unknown',
      };
      final store = feedbackFactsOf(iphone('App Store'), version: '0.5.0+60');
      expect(store.system, 'iOS 26.1, iPhone17,1');
      expect(store.install, 'App Store');
      expect(
        feedbackFactsOf(iphone('TestFlight'), version: '').install,
        'TestFlight',
      );
      expect(
        feedbackFactsOf(iphone('unknown'), version: '').install,
        'unknown',
      );
      // Nothing else the channel might say is taken for a store.
      expect(
        feedbackFactsOf({
          ...iphone('Play'),
          'installerKnown': true,
        }, version: '').install,
        'unknown',
      );
      expect(
        feedbackFactsOf({'os': 'iOS'}, version: '').system,
        'iOS ?, device unknown',
      );
    });

    test('read through the device channel', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('io.github.paxel.oldbrainfix/device');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'facts');
        return {
          'os': 'iOS',
          'release': '26.1',
          'manufacturer': 'Apple',
          'model': 'iPhone17,1',
          'installer': 'TestFlight',
          'installerKnown': true,
        };
      });
      final facts = await readFeedbackFacts();
      expect(facts.system, 'iOS 26.1, iPhone17,1');
      expect(facts.install, 'TestFlight');
    });
  });

  group('the text sent', () {
    test('the words first, then each fact ticked, nothing of one not', () {
      expect(
        feedbackBody(
          ' It counts wrong. ',
          version: facts.version,
          system: facts.system,
          install: facts.install,
        ),
        'It counts wrong.\n\n'
        'Version: 0.4.0+57\n'
        'System: Android 14 (SDK 34), Google Pixel 7\n'
        'Installed from: Play',
      );
      expect(
        feedbackBody('Hi', system: facts.system),
        'Hi\n\nSystem: Android 14 (SDK 34), Google Pixel 7',
      );
      expect(feedbackBody('Hi'), 'Hi');
    });

    test('the notification taps before the crash report, the oldest '
        'left out where ten would not fit a mail link (obf-1039)', () {
      final ten = [
        for (var i = 0; i < 10; i++)
          '2026-10-24T09:0$i:00.000Z headsUp '
              'routine=routine:${'f' * 32} occurrence=2026-10-24T08:00 '
              'from=background -> agenda coming day, marked',
      ];
      // Ten fit beside a few words; beside many, the oldest give way.
      final words = 'The alarm opened nothing. ' * 16;
      final body = feedbackBody(
        words,
        version: '0.8.0+90',
        system: 'Android 15 (SDK 35), Google Pixel 8',
        install: 'F-Droid',
        taps: ten.join('\n'),
      );
      expect(body.length, lessThanOrEqualTo(mailBodyLimit));
      expect(body, contains('Notification taps:\n'));
      expect(body, contains(ten.last));
      expect(body, isNot(contains(ten.first)));
      expect(
        feedbackBody('Hi', taps: ten.join('\n')),
        contains(ten.join('\n')),
      );
      final withCrash = feedbackBody('Hi', taps: ten.last, crash: 'boom');
      expect(
        withCrash.indexOf('Notification taps:'),
        lessThan(withCrash.indexOf('Last crash report:')),
      );
      expect(
        feedbackBody('Hi', taps: ten.first),
        'Hi\n\nNotification taps:\n${ten.first}',
      );
    });

    test('the crash report last, thinned and cut to fit a mail link', () {
      final frames = [
        for (var i = 0; i < 200; i++)
          '#$i      main (package:oldbrainfix/src/app.dart:$i:1)',
      ];
      final crash =
          'Old Brain Fix 0.4.0+57\n\nStateError: boom\n'
          '#900     _rootRun (dart:async/zone.dart:1:1)\n${frames.join('\n')}';
      final body = feedbackBody('Words', version: '0.4.0+57', crash: crash);
      expect(
        body,
        startsWith('Words\n\nVersion: 0.4.0+57\n\nLast crash report:\n'),
      );
      expect(body, contains('StateError: boom'));
      expect(body, isNot(contains('dart:async')));
      expect(body.length, mailBodyLimit);
      // The words are the user's: a line looking like a frame stays.
      expect(feedbackBody('#1 bug', crash: 'x'), startsWith('#1 bug\n'));
    });
  });

  group('the page', () {
    late Store store;
    late Directory dir;
    late FakeBundles bundles;
    late List<String> mailed;

    setUp(() {
      // The Pack's work runs inline but where a test puts the isolate back.
      packWork = <R>(work) async => work();
      packWorkRuns = 0;
      store = Store.inMemory()
        ..starterSetOffered = true
        ..alarmSetupDone = true;
      dir = Directory.systemTemp.createTempSync('feedback_');
      bundles = FakeBundles(dir);
      mailed = [];
    });
    tearDown(() {
      packWork = Isolate.run;
      store.close();
      dir.deleteSync(recursive: true);
    });

    Future<AppLocalizations> open(
      WidgetTester tester, {
      ({String text, DateTime at})? crash,
      ({String text, int count})? taps,
      Locale locale = const Locale('en'),
      bool tall = true,
    }) async {
      // Tall, so the whole page is built: the list builds only what
      // shows.
      tester.view.physicalSize = Size(1080, tall ? 8000 : 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BundleScope(
            bundles: bundles,
            child: FeedbackScreen(
              store: store,
              facts: () async => facts,
              crash: () => crash,
              taps: () => taps,
              mail: (body) async => mailed.add(body),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return AppLocalizations.delegate.load(locale);
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    String preview(WidgetTester tester) => tester
        .widget<SelectableText>(find.byKey(const ValueKey('feedback-preview')))
        .data!;

    bool enabled(WidgetTester tester, String key) =>
        tester.widget<ButtonStyleButton>(find.byKey(ValueKey(key))).enabled;

    bool? ticked(WidgetTester tester, String key) =>
        tester.widget<Checkbox>(find.byKey(ValueKey('feedback-$key'))).value;

    testWidgets('the facts ticked and the crash off at first; the preview '
        'follows the ticks; Mail sends exactly the preview', (tester) async {
      final t = await open(
        tester,
        crash: (text: 'StateError: boom', at: DateTime(2026, 11, 2, 14, 2)),
      );
      expect(ticked(tester, 'version'), isTrue);
      expect(ticked(tester, 'system'), isTrue);
      expect(ticked(tester, 'install'), isTrue);
      expect(ticked(tester, 'crash'), isFalse);
      expect(ticked(tester, 'notes'), isFalse);
      expect(find.text(t.feedbackTextFirst), findsOneWidget);
      expect(enabled(tester, 'feedback-mail'), isFalse);
      expect(enabled(tester, 'feedback-share'), isFalse);

      await tester.enterText(
        find.byKey(const ValueKey('feedback-text')),
        'It counts wrong.',
      );
      await tester.pump();
      expect(
        preview(tester),
        feedbackBody(
          'It counts wrong.',
          version: facts.version,
          system: facts.system,
          install: facts.install,
        ),
      );
      await tap(tester, find.byKey(const ValueKey('feedback-system')));
      await tap(tester, find.byKey(const ValueKey('feedback-crash')));
      final shown = preview(tester);
      expect(shown, isNot(contains('Pixel')));
      expect(shown, contains('StateError: boom'));
      expect(shown, contains('Installed from: Play'));
      expect(mailed, isEmpty, reason: 'nothing leaves without a tap');

      await tap(tester, find.byKey(const ValueKey('feedback-mail')));
      expect(mailed, [shown]);
    });

    testWidgets('the last notification taps go along, ticked at first, and '
        'stay home unticked (obf-1039)', (tester) async {
      const trace =
          '2026-10-24T09:00:00.000Z occurrence routine=routine:a '
          'occurrence=2026-10-24T08:00 from=background -> agenda today, marked';
      final t = await open(tester, taps: (text: trace, count: 1));
      expect(ticked(tester, 'taps'), isTrue);
      expect(find.text(t.feedbackTapsKept(1)), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('feedback-text')),
        'The alarm opened nothing.',
      );
      await tester.pump();
      expect(
        preview(tester),
        feedbackBody(
          'The alarm opened nothing.',
          version: facts.version,
          system: facts.system,
          install: facts.install,
          taps: trace,
        ),
      );
      expect(preview(tester), contains('Notification taps:\n$trace'));

      await tap(tester, find.byKey(const ValueKey('feedback-taps')));
      expect(ticked(tester, 'taps'), isFalse);
      expect(preview(tester), isNot(contains('Notification taps')));
    });

    testWidgets('each box\'s edge lines up with the start of its text '
        '(obf-1134)', (tester) async {
      final t = await open(tester);
      for (final (key, title) in [
        ('version', t.feedbackVersion),
        ('crash', t.feedbackCrash),
        ('notes', t.feedbackNotes),
      ]) {
        final box = find.byKey(ValueKey('feedback-$key'));
        await tester.ensureVisible(box);
        await tester.pumpAndSettle();
        expect(
          tester.getCenter(box).dx - Checkbox.width / 2,
          tester.getTopLeft(find.text(title)).dx,
          reason: key,
        );
      }
    });

    testWidgets('without notification taps kept their tick is greyed', (
      tester,
    ) async {
      final t = await open(tester);
      expect(find.text(t.feedbackTapsNone), findsOneWidget);
      expect(
        tester
            .widget<Checkbox>(find.byKey(const ValueKey('feedback-taps')))
            .onChanged,
        isNull,
      );
    });

    testWidgets('without a crash report kept its tick is greyed', (
      tester,
    ) async {
      final t = await open(tester);
      expect(find.text(t.feedbackCrashNone), findsOneWidget);
      final box = tester.widget<Checkbox>(
        find.byKey(const ValueKey('feedback-crash')),
      );
      expect(box.onChanged, isNull);
    });

    testWidgets('text too long for a mail link goes only through Share', (
      tester,
    ) async {
      final t = await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('feedback-text')),
        'x' * (mailBodyLimit + 1),
      );
      await tester.pump();
      expect(enabled(tester, 'feedback-mail'), isFalse);
      expect(enabled(tester, 'feedback-share'), isTrue);
      expect(find.text(t.feedbackTooLongForMail), findsOneWidget);
    });

    testWidgets('Notes go along as a Pack picked in its tree, beside the '
        'text to the share sheet, addressed for a mail app', (tester) async {
      final places = Places(store);
      final health = places.addArea('Health');
      Notes(store).capture('Drink water', place: health.id);
      Notes(store).capture('Loose thought');
      final t = await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('feedback-text')),
        'Look at these.',
      );
      await tap(tester, find.byKey(const ValueKey('feedback-notes')));
      expect(find.text(t.feedbackNotesTitle), findsOneWidget);
      expect(find.text('Health'), findsOneWidget);
      final pack = store.packOfAll();
      final water = pack.notes.indexWhere((n) => n.text == 'Drink water');
      final box = find.byKey(ValueKey('pack-item-${PackItemKeys.note(water)}'));
      expect(tester.widget<CheckboxListTile>(box).value, isFalse);
      await tap(tester, box);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(ticked(tester, 'notes'), isTrue);
      expect(find.byKey(const ValueKey('feedback-along')), findsOneWidget);
      expect(find.text(t.feedbackPackNotInMail), findsOneWidget);
      final shown = preview(tester);
      await tap(tester, find.byKey(const ValueKey('feedback-share')));
      final sent = bundles.texts.single;
      expect(sent.text, shown);
      expect(sent.files.single.type, packMimeType);
      expect(bundles.mails.single, (to: crashMail, subject: feedbackSubject));
      final opened = Store.inMemory().openPack(
        bundles.fileBytes[sent.files.single.path]!,
      );
      expect(opened.pack.notes.map((n) => n.text), ['Drink water']);
    });

    testWidgets("the tree lists the Areas in the person's own order, "
        'by the names shown until one is moved (#280)', (tester) async {
      Places(store).plantStarterSet({'household', 'work', 'car'});
      for (final slug in ['household', 'work', 'car']) {
        Notes(store).capture(
          'About $slug',
          place: Places.starterId(PlaceKeys.typeArea, slug),
        );
      }
      await open(tester, locale: const Locale('de'));
      await tap(tester, find.byKey(const ValueKey('feedback-notes')));
      // A Pack carries the stored names; in German they stand as
      // Arbeit, Auto, Haushalt do on the Areas list.
      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(
        ['Household', 'Car', 'Work']..sort((a, b) => top(a).compareTo(top(b))),
        ['Work', 'Car', 'Household'],
      );
    });

    testWidgets('the Pack is written on another isolate, Share… waiting '
        'meanwhile', (tester) async {
      Notes(store).capture('Drink water');
      final t = await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('feedback-text')),
        'Look at this.',
      );
      await tap(tester, find.byKey(const ValueKey('feedback-notes')));
      await tap(tester, find.byKey(const ValueKey('pack-tick-all')));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text(t.feedbackPackNotInMail), findsOneWidget);
      packWork = Isolate.run;
      final share = find.byKey(const ValueKey('feedback-share'));
      await tester.ensureVisible(share);
      await tester.pumpAndSettle();
      await tester.tap(share);
      await tester.pump();
      await tester.pump();
      expect(enabled(tester, 'feedback-share'), isFalse);
      expect(
        find.descendant(
          of: share,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(bundles.texts, isEmpty);
      // The result arrives on the real clock, what awaits it on the
      // test's.
      for (var i = 0; i < 600 && bundles.texts.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(packWorkRuns, 1);
      expect(enabled(tester, 'feedback-share'), isTrue);
      final sent = bundles.texts.single;
      final opened = Store.inMemory().openPack(
        bundles.fileBytes[sent.files.single.path]!,
      );
      expect(opened.pack.notes.map((n) => n.text), ['Drink water']);
    });

    testWidgets('what the ticks pick and the size are worked out when the '
        'ticks change, not on each build', (tester) async {
      Notes(store).capture('Drink water');
      Notes(store).capture('Loose thought');
      final t = await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('feedback-text')),
        'Look.',
      );
      await tester.pump();
      packTicksWorkedOut = 0;
      await tap(tester, find.byKey(const ValueKey('feedback-notes')));
      // The tree's page, once as it opens.
      expect(packTicksWorkedOut, 1);
      await tap(tester, find.byKey(const ValueKey('pack-tick-all')));
      expect(packTicksWorkedOut, 2);
      await tester.pageBack();
      await tester.pumpAndSettle();
      // The page's own, once as the tree closes.
      expect(packTicksWorkedOut, 3);
      expect(find.text(t.feedbackPackNotInMail), findsOneWidget);
      // Builds that change no tick work out nothing again.
      await tester.enterText(
        find.byKey(const ValueKey('feedback-text')),
        'Look again.',
      );
      await tap(tester, find.byKey(const ValueKey('feedback-version')));
      expect(packTicksWorkedOut, 3);
      expect(find.byKey(const ValueKey('feedback-along')), findsOneWidget);
    });

    testWidgets('a tree left with nothing picked sends no Notes', (
      tester,
    ) async {
      Notes(store).capture('Loose thought');
      await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('feedback-text')),
        'Hello',
      );
      await tap(tester, find.byKey(const ValueKey('feedback-notes')));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(ticked(tester, 'notes'), isFalse);
      await tap(tester, find.byKey(const ValueKey('feedback-share')));
      expect(bundles.texts.single.files, isEmpty);
    });

    testWidgets('fits a phone in German', (tester) async {
      final t = await open(
        tester,
        locale: const Locale('de'),
        tall: false,
        crash: (text: 'boom', at: DateTime(2026, 11, 2, 14, 2)),
      );
      expect(find.text(t.feedbackTitle), findsOneWidget);
      expect(t.feedbackTitle, 'Feedback senden');
      expect(find.text('Vom 2.11.2026 14:02'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Settings ▸ Send feedback opens the page', (tester) async {
    final store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    addTearDown(store.close);
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: FakeAlarms()));
    await tester.pumpAndSettle();
    await openSettingsPage(tester, SettingsPage.help);
    final entry = find.byKey(const ValueKey('sendFeedback'));
    await tester.scrollUntilVisible(
      entry,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(FeedbackScreen), findsOneWidget);
  });
}
