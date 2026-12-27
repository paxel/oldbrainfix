import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/alarm_sync.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/auto_sync.dart';
import 'package:oldbrainfix/src/folder_platform.dart';
import 'package:oldbrainfix/src/import_run.dart';
import 'package:oldbrainfix/src/mail_fetch.dart';
import 'package:oldbrainfix/src/mailbox_screen.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart'
    show deviceWallClock;
import 'package:oldbrainfix/src/sync_platform.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'card_menu.dart';
import 'fake_alarms.dart';
import 'fake_import.dart';
import 'fake_mail.dart';
import 'open_settings.dart';

/// No discovery, but what the app asks of the periodic work is kept.
class _Background extends NoSync {
  bool? on;

  @override
  Future<void> setBackground(bool on, {bool folder = false}) async =>
      this.on = on;
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  late Store store;

  setUp(() {
    store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  void setUpMailbox({String? password = 'secret-123'}) => Mail(store).setUp(
    host: 'imap.example.org',
    username: 'anna@example.org',
    password: password,
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('the Mailbox page (obf-1323)', () {
    late FakeMailServer server;
    late MailFetcher fetcher;

    setUp(() {
      server = FakeMailServer();
      fetcher = MailFetcher(
        store: store,
        runner: const InlineJobRunner(NoFolders()),
        server: () => server,
      );
    });
    tearDown(() => fetcher.dispose());

    Future<void> open(WidgetTester tester) async {
      // Tall enough for the whole page, its choices of obf-1372 too.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          // A new page each time, read from the store anew.
          key: UniqueKey(),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MailboxScreen(store: store, fetcher: fetcher),
        ),
      );
      await tester.pumpAndSettle();
    }

    String typed(WidgetTester tester, String field) =>
        tester.widget<TextField>(key(field)).controller?.text ?? '';

    testWidgets('the eye shows the password typed and hides it again '
        '(obf-1398)', (tester) async {
      await open(tester);
      bool hidden() =>
          tester.widget<TextField>(key('mailbox-password')).obscureText;
      await tester.enterText(key('mailbox-password'), 'secret-123');
      expect(hidden(), isTrue);
      expect(find.byTooltip(en.secretShow), findsOneWidget);
      await tap(tester, key('mailbox-password-show'));
      expect(hidden(), isFalse);
      expect(find.byTooltip(en.secretHide), findsOneWidget);
      await tap(tester, key('mailbox-password-show'));
      expect(hidden(), isTrue);
    });

    testWidgets('Save sets the Mailbox up for every own Device and never '
        'shows the password', (tester) async {
      await open(tester);
      expect(typed(tester, 'mailbox-port'), '993');
      expect(key('mailbox-remove'), findsNothing);
      await tester.enterText(key('mailbox-host'), ' imap.example.org ');
      await tester.enterText(key('mailbox-username'), 'anna@example.org');
      await tester.enterText(key('mailbox-password'), 'secret-123');
      await tap(tester, key('mailbox-save'));

      final setup = Mail(store).setup;
      expect(setup?.host, 'imap.example.org');
      expect(setup?.port, 993);
      expect(setup?.username, 'anna@example.org');
      expect(setup?.password, 'secret-123');
      expect(key('mailbox-saved'), findsOneWidget);
      expect(typed(tester, 'mailbox-password'), isEmpty);
      expect(find.text(en.mailboxPasswordKept), findsOneWidget);

      // Opened again: the setup, but no password.
      await open(tester);
      expect(typed(tester, 'mailbox-host'), 'imap.example.org');
      expect(typed(tester, 'mailbox-username'), 'anna@example.org');
      expect(typed(tester, 'mailbox-password'), isEmpty);
      expect(find.textContaining('secret'), findsNothing);
      expect(find.text(en.mailboxPasswordKept), findsOneWidget);

      // Saved with the field left empty, the password stays.
      await tester.enterText(key('mailbox-port'), '143');
      await tap(tester, key('mailbox-save'));
      expect(Mail(store).setup?.port, 143);
      expect(Mail(store).setup?.password, 'secret-123');
    });

    testWidgets('POP3 moves the port, and IMAP may delete what it fetched '
        '(obf-1372)', (tester) async {
      await open(tester);
      expect(key('mailbox-after'), findsOneWidget);
      await tester.enterText(key('mailbox-host'), 'mail.example.org');
      await tester.enterText(key('mailbox-username'), 'anna@example.org');
      await tap(tester, key('mailbox-after-delete'));
      await tap(tester, key('mailbox-save'));
      var setup = Mail(store).setup;
      expect(
        (setup?.protocol, setup?.afterFetch, setup?.port),
        (MailProtocol.imap, MailAfterFetch.delete, 993),
      );

      // POP3: the port follows, and After fetching goes, as POP3 deletes.
      await tap(tester, key('mailbox-pop3'));
      expect(typed(tester, 'mailbox-port'), '995');
      expect(key('mailbox-after'), findsNothing);
      expect(find.text(en.mailboxPop3Deletes), findsOneWidget);
      await tap(tester, key('mailbox-save'));
      setup = Mail(store).setup;
      expect((setup?.protocol, setup?.port), (MailProtocol.pop3, 995));

      // Opened again, as saved.
      await open(tester);
      expect(key('mailbox-after'), findsNothing);
      expect(typed(tester, 'mailbox-port'), '995');
    });

    testWidgets('Save refuses an empty server and a port out of range, '
        'saying so under the fields', (tester) async {
      await open(tester);
      await tap(tester, key('mailbox-save'));
      expect(key('mailbox-refused'), findsOneWidget);
      expect(Mail(store).setup, isNull);

      await tester.enterText(key('mailbox-host'), 'imap.example.org');
      await tester.pump();
      expect(key('mailbox-refused'), findsNothing, reason: 'typed again');
      await tester.enterText(key('mailbox-username'), 'anna@example.org');
      await tester.enterText(key('mailbox-port'), '70000');
      await tap(tester, key('mailbox-save'));
      expect(key('mailbox-refused'), findsOneWidget);
      expect(Mail(store).setup, isNull);
    });

    testWidgets('Remove asks first, then takes the Mailbox off; the Area '
        'Mail and its Notes stay', (tester) async {
      setUpMailbox();
      final taken = Mail(store).take(fakeMail('a@example.org', 'Dentist'));
      final area = Mail(store).setup?.area ?? '';
      await open(tester);

      await tap(tester, key('mailbox-remove'));
      await tap(tester, find.text(en.cancel));
      expect(Mail(store).setup, isNotNull);

      await tap(tester, key('mailbox-remove'));
      await tap(tester, key('mailbox-remove-confirm'));
      expect(Mail(store).setup, isNull);
      expect(key('mailbox-remove'), findsNothing);
      expect(typed(tester, 'mailbox-host'), isEmpty);
      expect(Places(store).areaById(area), isNotNull);
      expect(Notes(store).byId(taken.noteId ?? ''), isNotNull);
    });

    testWidgets('Fetch now takes the Mails and says so in words', (
      tester,
    ) async {
      setUpMailbox();
      server.mails
        ..[1] = fakeMail('a@example.org', 'Dentist')
        ..[2] = fakeMail('b@example.org', 'Invoice');
      await open(tester);
      await tap(tester, key('mailbox-fetch'));

      expect(server.moved, [1, 2]);
      final area = Mail(store).setup?.area ?? '';
      expect(Notes(store).inside(area), hasLength(2));
      expect(key('mailbox-result'), findsOneWidget);
      expect(find.text(en.mailFetchedTaken(2)), findsOneWidget);
      expect(find.textContaining('Last fetch at'), findsOneWidget);

      // Again: nothing new.
      await tap(tester, key('mailbox-fetch'));
      expect(find.text(en.mailFetchedNone), findsOneWidget);
    });

    testWidgets('Fetch now saves what was typed first', (tester) async {
      server.mails[1] = fakeMail('a@example.org', 'Dentist');
      await open(tester);
      await tester.enterText(key('mailbox-host'), 'imap.example.org');
      await tester.enterText(key('mailbox-username'), 'anna@example.org');
      await tester.enterText(key('mailbox-password'), 'typed-pass');
      await tap(tester, key('mailbox-fetch'));
      expect(Mail(store).setup?.password, 'typed-pass');
      expect(server.password, 'typed-pass');
      expect(find.text(en.mailFetchedTaken(1)), findsOneWidget);
      expect(typed(tester, 'mailbox-password'), isEmpty);
    });

    testWidgets('each problem of the server is a sentence', (tester) async {
      setUpMailbox();
      server.mails[1] = fakeMail('a@example.org', 'Dentist');
      await open(tester);
      for (final (problem, said) in [
        (MailProblem.unreachable, en.mailProblemUnreachable),
        (MailProblem.certificate, en.mailProblemCertificate),
        (MailProblem.login, en.mailProblemLogin),
        (MailProblem.server, en.mailProblemServer),
      ]) {
        server.refuse = problem;
        await tap(tester, key('mailbox-fetch'));
        expect(find.text(said), findsOneWidget, reason: problem.name);
      }
      expect(server.moved, isEmpty);
    });

    testWidgets('without a password Fetch now says none is set up, and '
        'connects to nothing', (tester) async {
      setUpMailbox(password: null);
      await open(tester);
      await tap(tester, key('mailbox-fetch'));
      expect(find.text(en.mailProblemNotSetUp), findsOneWidget);
      expect(server.opened, 0);
    });
  });

  test('a fetch in words: each problem, each count, none and a failure', () {
    for (final (problem, said) in [
      (MailProblem.notSetUp, en.mailProblemNotSetUp),
      (MailProblem.area, en.mailProblemArea),
      (MailProblem.unreachable, en.mailProblemUnreachable),
      (MailProblem.certificate, en.mailProblemCertificate),
      (MailProblem.login, en.mailProblemLogin),
      (MailProblem.server, en.mailProblemServer),
    ]) {
      expect(mailFetchLines(en, MailFetchSummary(problem: problem)), [said]);
    }
    expect(
      mailFetchLines(
        en,
        const MailFetchSummary(
          taken: 3,
          held: 1,
          tooLarge: 2,
          failed: 1,
          left: 4,
        ),
      ),
      [
        '3 Mails became Notes.',
        '1 Mail was a Note already.',
        en.mailFetchedTooLarge(2),
        en.mailFetchedFailed(1),
        '4 Mails wait for the next fetch.',
      ],
    );
    // The server's own answer stands under the refusal (obf-1399).
    expect(
      mailFetchLines(
        en,
        const MailFetchSummary(
          problem: MailProblem.login,
          said: '[AUTH] Application-specific password required',
        ),
      ),
      [
        en.mailProblemLogin,
        'The server says: [AUTH] Application-specific password required',
      ],
    );
    expect(mailFetchLines(en, const MailFetchSummary()), ['No new Mails.']);
    expect(mailFetchLines(en, null), [en.mailFetchFailed]);
  });

  group('in the app (obf-1323)', () {
    late FakeMailServer server;

    setUp(() => server = FakeMailServer());

    Future<void> start(
      WidgetTester tester, {
      SyncPlatform sync = const NoSync(),
      bool settle = true,
    }) async {
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: FakeAlarms(),
          folders: FakeImportFolders(),
          sync: sync,
          mailServer: () => server,
        ),
      );
      if (settle) await tester.pumpAndSettle();
    }

    Future<void> comeBack(WidgetTester tester) async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    testWidgets('opening and coming back fetch nothing without a Mailbox, '
        'quietly', (tester) async {
      await start(tester);
      await comeBack(tester);
      expect(server.opened, 0);
      expect(find.byKey(const Key('activityIcon')), findsNothing);
    });

    testWidgets('opening and coming back fetch the Mailbox', (tester) async {
      setUpMailbox();
      server.mails[1] = fakeMail('a@example.org', 'Dentist');
      await start(tester);
      expect(server.opened, 1);
      expect(server.moved, [1]);
      final area = Mail(store).setup?.area ?? '';
      expect(Places(store).areaById(area)?.name, 'Mail');

      server.mails[2] = fakeMail('b@example.org', 'Invoice');
      await comeBack(tester);
      expect(server.opened, 2);
      expect(Notes(store).inside(area), hasLength(2));
    });

    testWidgets('a fetch turns the ring and is on the page Running with '
        'Abort, no Pause; Abort leaves the Mails and holds the next fetch', (
      tester,
    ) async {
      setUpMailbox();
      server
        ..mails[1] = fakeMail('a@example.org', 'Dentist')
        ..mails[2] = fakeMail('b@example.org', 'Invoice')
        ..gate = Completer<void>();
      await start(tester, settle: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('activityMoving')), findsWidgets);

      await openRunningPage(tester);
      expect(find.text(en.jobsMail), findsOneWidget);
      expect(find.text(en.jobsMailAbort), findsOneWidget);
      expect(key('running-pause'), findsNothing);
      await tester.tap(key('running-abort'));
      await tester.pump();

      server.gate?.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text(en.jobsMailStopped(0, 2)), findsOneWidget);
      expect(server.moved, isEmpty);
      expect(server.mails, hasLength(2));

      // Held until Fetch now or the next start.
      await tester.pumpAndSettle();
      await comeBack(tester);
      expect(server.opened, 1);
    });

    testWidgets('Mail on the Imports opens the Mailbox page with Fetch '
        'now', (tester) async {
      // Tall enough for the whole page, its choices of obf-1372 too.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await start(tester);
      await openImports(tester);
      await tap(tester, key('importMail'));
      expect(find.byType(MailboxScreen), findsOneWidget);
      expect(key('mailbox-fetch'), findsOneWidget);
    });

    testWidgets('the Area Mail\'s ⋮ offers Mailbox…, keeping to seven '
        'entries; another Area\'s does not', (tester) async {
      setUpMailbox();
      Mail(store).take(fakeMail('a@example.org', 'Dentist'));
      final mail = Mail(store).setup?.area ?? '';
      final home = Places(store).addArea('Home');
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await start(tester);
      await swipeToAreas(tester);
      await tester.pumpAndSettle();

      await tap(tester, key('area-menu-${home.id}'));
      expect(key('area-mailbox-${home.id}'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tap(tester, key('area-menu-$mail'));
      expect(menuEntries(tester), lessThanOrEqualTo(7));
      expect(key('area-mailbox-$mail'), findsOneWidget);
      // Delete is still there, under More… where the menu is full.
      if (key('menu-more').evaluate().isNotEmpty) {
        await tap(tester, key('menu-more'));
      }
      expect(find.text(en.delete), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tap(tester, key('area-menu-$mail'));
      await tap(tester, key('area-mailbox-$mail'));
      expect(find.byType(MailboxScreen), findsOneWidget);
      expect(
        tester.widget<TextField>(key('mailbox-host')).controller?.text,
        'imap.example.org',
      );
    });

    testWidgets('the periodic work runs while a Mailbox with its password '
        'is set up', (tester) async {
      final sync = _Background();
      await start(tester, sync: sync);
      expect(sync.on, isFalse);

      setUpMailbox();
      await comeBack(tester);
      expect(sync.on, isTrue);
    });
  });

  testWidgets('the background sync fetches the Mailbox, and nothing '
      'without one', (tester) async {
    final server = FakeMailServer({1: fakeMail('a@example.org', 'Dentist')});
    final alarms = AlarmSync(
      store: store,
      platform: FakeAlarms(),
      wallClock: deviceWallClock,
    );
    addTearDown(alarms.dispose);
    alarms.setTexts(en, 'en');
    Future<void> run() => backgroundSync(
      store: store,
      platform: const NoSync(),
      alarms: alarms,
      name: 'Pixel',
      mail: () => server,
    );

    await run();
    expect(server.opened, 0);

    setUpMailbox();
    await run();
    expect(server.opened, 1);
    expect(server.moved, [1]);
    expect(Notes(store).inside(Mail(store).setup?.area ?? ''), hasLength(1));
  });
}
