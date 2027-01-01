import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/app_links.dart';
import 'package:oldbrainfix/src/ask_bot.dart';
import 'package:oldbrainfix/src/ask_screen.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/look.dart';
import 'package:oldbrainfix/src/place_names.dart';
import 'package:oldbrainfix/src/bundle_platform.dart';
import 'package:oldbrainfix/src/setting_badges.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix/src/side_by_side.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'bundle_test.dart' show FakeBundles;
import 'fake_alarms.dart';
import 'fake_ask.dart';
import 'fake_secrets.dart';
import 'open_settings.dart';
import 'unfold_merge.dart';

/// Asking from the phone (#267, obf-1192, ADR 0063): the phone asks the
/// provider entered on it directly, through the Dart core, only once the
/// user allowed that provider; no computer is involved. Answers link
/// their Notes, which open here, and can be kept as a Note, copied, added
/// to a Note and shared (#316), and reported by mail (obf-1193); a
/// question not answered says why under it. The questions stand as a
/// thread, the oldest first, each with Edit (#315).
void main() {
  late Store store;
  late Announcements announcements;
  late List<AppLink> opened;

  /// The links Report answer opened, and whether a mail app takes them.
  late List<Uri> mailed;
  late bool mailOpens;

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 11, 13, 9))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    announcements = Announcements();
    opened = [];
    mailed = [];
    mailOpens = true;
  });
  tearDown(() {
    store.close();
    announcements.dispose();
  });

  Finder key(String value) => find.byKey(ValueKey(value));

  /// The Ask page over a page that opens it, asking through [provider]
  /// the provider [bots] holds, on a tall screen unless [size] says
  /// otherwise.
  Future<void> pumpAsk(
    WidgetTester tester,
    FakeProvider provider, {
    AskBotStore? bots,
    Size size = const Size(1200, 3600),
    BundlePlatform bundles = const NoBundles(),
    Locale locale = const Locale('en'),
    bool linksOpenPages = false,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: locale,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => AnnouncementsScope(
          announcements: announcements,
          child: AppLinkScope(
            onOpen: (context, link) async {
              opened.add(link);
              if (!linksOpenPages) return;
              // A page for the link, as the app opens a Note.
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    appBar: AppBar(),
                    body: Text('page of ${link.target}'),
                  ),
                ),
              );
            },
            child: BundleScope(
              bundles: bundles,
              child: AskBotScope(
                bot: bots ?? fakeBots(),
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => openAsk(
                context,
                store,
                transport: provider,
                mail: (url) async {
                  mailed.add(url);
                  return mailOpens;
                },
                version: () async => '1.0.0+7',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> ask(WidgetTester tester, String question) async {
    await tester.enterText(key('ask-question'), question);
    await tester.tap(key('ask-button'));
    await tester.pumpAndSettle();
  }

  String field(WidgetTester tester) =>
      tester.widget<TextField>(key('ask-question')).controller!.text;

  /// The model reads [notes] in full before it answers.
  void reads(FakeProvider provider, List<Note> notes) {
    for (final note in notes) {
      provider.tool('read_note', {'id': note.id});
    }
  }

  group('the permission', () {
    testWidgets('names the phone\'s own provider and what is sent, and '
        'nothing is asked before it is given', (tester) async {
      final claude = FakeProvider();
      await pumpAsk(tester, claude);
      expect(key('ask-consent'), findsOneWidget);
      expect(
        find.text(
          'Your questions go from this phone to Anthropic, model '
          'claude-opus-5-5, at https://api.anthropic.com/v1/messages.',
        ),
        findsOneWidget,
      );
      expect(find.text('What Anthropic receives:'), findsOneWidget);
      expect(
        find.text('The names of your Areas, Topics and tags.'),
        findsOneWidget,
      );
      expect(find.textContaining('Attachment Texts'), findsOneWidget);
      expect(find.textContaining('Nothing Hidden from AI'), findsOneWidget);
      expect(key('ask-question'), findsNothing, reason: 'no question yet');

      // Not now leaves without allowing anything.
      await tester.tap(key('ask-not-now'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(store.askAllowed(fakeClaude), isFalse);
      expect(claude.sent, isEmpty);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(key('ask-consent'), findsOneWidget, reason: 'asked again');
      await tester.tap(key('ask-allow'));
      await tester.pumpAndSettle();
      expect(store.askAllowed(fakeClaude), isTrue);
      expect(claude.sent, isEmpty);
      await ask(tester, 'Where is my passport?');
      expect(claude.questions, ['Where is my passport?']);
      expect(find.text('An answer.'), findsOneWidget);

      // Once allowed, the page opens at the question.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(key('ask-consent'), findsNothing);
      expect(key('ask-question'), findsOneWidget);
      expect(
        find.text(
          'Questions go from this phone to Anthropic, model '
          'claude-opus-5-5. Only what the model finds and reads in your '
          'Notes is sent there, never what is Hidden from AI.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('is asked again when another provider, address or model is '
        'entered, the question kept in the field and not sent', (tester) async {
      store.allowAsking(fakeClaude);
      final secrets = FakeSecrets();
      final bots = AskBotStore(secrets)..keep(AskBot(anthropic: fakeClaude));
      final provider = FakeProvider();
      await pumpAsk(tester, provider, bots: bots);
      await ask(tester, 'First?');
      expect(provider.questions, hasLength(1));

      final deepseek = AskProvider.entered(
        AskProtocol.openai,
        url: 'https://api.deepseek.com/v1',
        model: 'deepseek-chat',
        key: 'sk-d',
      );
      bots.keep(AskBot(protocol: AskProtocol.openai, openai: deepseek));
      await ask(tester, 'Second?');
      expect(provider.questions, hasLength(1), reason: 'not sent yet');
      expect(key('ask-consent'), findsOneWidget);
      expect(find.text('What api.deepseek.com receives:'), findsOneWidget);
      await tester.tap(key('ask-allow'));
      await tester.pumpAndSettle();
      expect(field(tester), 'Second?', reason: 'the question waits');
      // Told to search first, it answers once more.
      for (var i = 0; i < 2; i++) {
        provider.replies.add((
          200,
          {
            'choices': [
              {
                'finish_reason': 'stop',
                'message': {'content': 'Deep.', 'role': 'assistant'},
              },
            ],
          },
        ));
      }
      await tester.tap(key('ask-button'));
      await tester.pumpAndSettle();
      expect(provider.questions.last, 'Second?');
      expect(
        provider.sent.last.url,
        'https://api.deepseek.com/v1/chat/completions',
        reason: 'straight to the provider entered',
      );

      // Another model, or another address, is another permission too.
      for (final other in [
        AskProvider.entered(
          AskProtocol.openai,
          url: 'https://api.deepseek.com/v1',
          model: 'deepseek-reasoner',
        ),
        AskProvider.entered(
          AskProtocol.openai,
          url: 'https://openrouter.ai/api/v1',
          model: 'deepseek-chat',
        ),
      ]) {
        final before = provider.sent.length;
        bots.keep(AskBot(protocol: AskProtocol.openai, openai: other));
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(key('ask-consent'), findsOneWidget, reason: '$other');
        expect(provider.sent, hasLength(before), reason: '$other');
      }
    });

    testWidgets('a provider that cannot be asked yet offers no permission: '
        'the question field says why and what to do, Ask cannot be pressed, '
        'and Set up provider opens its page (#317)', (tester) async {
      for (final (provider, said) in [
        (
          AskProvider.entered(AskProtocol.anthropic),
          'Anthropic has no API key on this phone. Enter the API key under '
              'Provider, the gear at the top of Ask.',
        ),
        (
          AskProvider.entered(
            AskProtocol.openai,
            url: 'https://llm.example.org/v1',
          ),
          'No model is named for Ask on this phone. Name a model under '
              'Provider, the gear at the top of Ask.',
        ),
        (
          AskProvider.entered(
            AskProtocol.openai,
            url: 'http://llm.example.org/v1',
            model: 'qwen2.5:3b',
          ),
          'This phone may not ask llm.example.org at its address. Use an '
              'https:// address under Provider, the gear at the top of Ask; '
              'http:// only on this phone or the home network.',
        ),
      ]) {
        final fake = FakeProvider();
        await pumpAsk(tester, fake, bots: fakeBots(provider));
        expect(key('ask-consent'), findsNothing, reason: said);
        expect(key('ask-question'), findsOneWidget, reason: said);
        expect(find.text(said), findsOneWidget);
        expect(key('ask-sends'), findsNothing, reason: said);
        expect(
          tester.widget<FilledButton>(key('ask-button')).onPressed,
          isNull,
          reason: 'Ask cannot be pressed: $said',
        );
        await tester.enterText(key('ask-question'), 'Where?');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        expect(fake.sent, isEmpty, reason: said);
        expect(find.text(said), findsOneWidget, reason: 'it stays: $said');
        expect(key('ask-set-up'), findsOneWidget, reason: said);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('Set up provider opens the provider\'s page; the key typed '
        'there counts on the way back, and the permission names it', (
      tester,
    ) async {
      final secrets = FakeSecrets();
      final fake = FakeProvider();
      await pumpAsk(tester, fake, bots: AskBotStore(secrets));
      expect(find.textContaining('has no API key'), findsOneWidget);
      await tester.tap(key('ask-set-up'));
      await tester.pumpAndSettle();
      expect(key('ask-bot'), findsOneWidget);
      await tester.enterText(key('ask-bot-key'), 'sk-new');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(key('ask-consent'), findsOneWidget);
      expect(
        find.textContaining('to Anthropic, model claude-opus-5-5'),
        findsOneWidget,
      );
      expect(
        jsonDecode(secrets.kept['ask-bot']!),
        containsPair('anthropic', containsPair('key', 'sk-new')),
        reason: 'kept in the secure storage on leaving',
      );
      await tester.tap(key('ask-allow'));
      await tester.pumpAndSettle();
      await ask(tester, 'Where?');
      expect(fake.sent.first.header('x-api-key'), 'sk-new');
    });
  });

  group('answers', () {
    testWidgets('come from the phone\'s provider with no computer paired, '
        'link the Notes read, which open, and a follow-up carries the '
        'earlier exchanges', (tester) async {
      store.allowAsking(fakeClaude);
      expect(store.pairedDevices(), isEmpty);
      final passport = Notes(store).capture('Passport\nIn the blue folder');
      final fake = FakeProvider(
        answer: (question) => question.startsWith('Where')
            ? 'In the [blue folder](oldbrainfix://note/${passport.id}).'
            : 'Since May.',
      );
      reads(fake, [passport]);
      await pumpAsk(tester, fake);
      await ask(tester, 'Where is my passport?');
      expect(fake.sent.first.url, anthropicUrl);
      expect(fake.sent.first.header('x-api-key'), 'sk-test');
      expect(find.text('From these Notes'), findsOneWidget);
      await tester.tap(key('ask-source-0-${passport.id}'));
      await tester.pumpAndSettle();
      expect(opened, [AppLink(AppLinkKind.note, passport.id)]);
      expect(find.text('Passport'), findsOneWidget);

      await ask(tester, 'Since when?');
      expect(fake.turns.last, contains('Q: Where is my passport?'));
      expect(
        fake.turns.last,
        contains('A: In the [blue folder]'),
        reason: 'the earlier answer goes along',
      );
      // A thread, the oldest first (#315).
      expect(
        tester.getTopLeft(find.text('Where is my passport?')).dy,
        lessThan(tester.getTopLeft(find.text('Since when?')).dy),
      );
      await tester.tap(key('ask-start-over'));
      await tester.pumpAndSettle();
      expect(find.text('Since when?'), findsNothing);
      await ask(tester, 'Anew?');
      expect(
        fake.turns.last,
        isNot(contains('Earlier in this session')),
        reason: 'started over',
      );
    });

    testWidgets('show the other Notes read as "Also read" under the linked '
        'ones, which open', (tester) async {
      store.allowAsking(fakeClaude);
      final passport = Notes(store).capture('Passport\nIn the blue folder');
      final booth = Notes(store).capture('Photo booth at the station');
      final fake = FakeProvider(
        answer: (_) =>
            'In the [blue folder](oldbrainfix://note/${passport.id}).',
      );
      reads(fake, [booth, passport]);
      await pumpAsk(tester, fake);
      await ask(tester, 'Where is my passport?');
      expect(find.text('Also read'), findsOneWidget);
      expect(key('ask-source-0-${passport.id}'), findsOneWidget);
      expect(key('ask-also-read-0-${booth.id}'), findsOneWidget);
      expect(
        key('ask-also-read-0-${passport.id}'),
        findsNothing,
        reason: 'linked, so above',
      );
      // Linked first, then "Also read" under them.
      expect(
        tester.getTopLeft(key('ask-source-0-${passport.id}')).dy,
        lessThan(tester.getTopLeft(key('ask-also-read-0')).dy),
      );
      await tester.tap(key('ask-also-read-0-${booth.id}'));
      await tester.pumpAndSettle();
      expect(opened, [AppLink(AppLinkKind.note, booth.id)]);
    });

    testWidgets('say when a source could not be checked, and only then', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      final passport = Notes(store).capture('Passport\nIn the blue folder');
      final fake = FakeProvider(
        answer: (_) =>
            'In the [blue folder](oldbrainfix://note/${passport.id}).',
      );
      await pumpAsk(tester, fake);
      // Linked, never read.
      await ask(tester, 'Where is my passport?');
      expect(key('ask-unchecked-0'), findsOneWidget);
      expect(find.text('A source could not be checked.'), findsOneWidget);
      reads(fake, [passport]);
      await ask(tester, 'And the ID card?');
      expect(key('ask-unchecked-0'), findsOneWidget);
      expect(key('ask-unchecked-1'), findsNothing);
      expect(find.text('A source could not be checked.'), findsOneWidget);
    });

    testWidgets('the guide is read in the language of the app '
        '(obf-1223)', (tester) async {
      store.allowAsking(fakeClaude);
      final fake = FakeProvider()
        ..tool('read_guide', {'page': 'getting-started'});
      await pumpAsk(tester, fake, locale: const Locale('de'));
      await tester.enterText(key('ask-question'), 'Wie fange ich an?');
      await tester.tap(key('ask-button'));
      await tester.pumpAndSettle();
      expect(fake.sent, hasLength(2));
      expect(fake.sent[1].body, contains('Erste Schritte'));
      expect(fake.sent[1].body, isNot(contains('Getting started')));
    });

    testWidgets('Keep as Note saves the question and the answer as a '
        'Markdown Note in Unsorted with no Nudge', (tester) async {
      store.allowAsking(fakeClaude);
      final fake = FakeProvider(answer: (_) => '**Tuesday** at 9.');
      await pumpAsk(tester, fake);
      await ask(tester, 'When is the dentist?');
      final before = Notes(store).all().length;
      await tester.tap(key('ask-keep-0'));
      await tester.pumpAndSettle();
      final all = Notes(store).all();
      expect(all, hasLength(before + 1));
      final kept = all.firstWhere((n) => n.text.startsWith('When is'));
      expect(kept.text, 'When is the dentist?\n\n**Tuesday** at 9.');
      expect(kept.textFormat, TextFormats.markdown);
      expect(kept.place, isNull, reason: 'Unsorted');
      expect(kept.nudge, isNull, reason: 'no Nudge');
      expect(key('ask-keep-0'), findsNothing);
      await tester.tap(key('ask-kept-0'));
      await tester.pumpAndSettle();
      expect(opened, [AppLink(AppLinkKind.note, kept.id)]);
    });
  });

  group('the thread kept (obf-1228)', () {
    Future<void> reopen(WidgetTester tester) async {
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('stays through leaving the page and a new start of the app '
        'until Start over, on this phone only', (tester) async {
      store.allowAsking(fakeClaude);
      final passport = Notes(store).capture('Passport\nIn the blue folder');
      final fake = FakeProvider(
        answer: (question) => question.startsWith('Where')
            ? 'In the [blue folder](oldbrainfix://note/${passport.id}).'
            : 'Since May.',
      );
      reads(fake, [passport]);
      await pumpAsk(tester, fake);
      await ask(tester, 'Where is my passport?');
      await ask(tester, 'Since when?');
      await tester.tap(key('ask-keep-1'));
      await tester.pumpAndSettle();
      final entries = store.allEntries().length;

      await reopen(tester);
      expect(
        tester.widget<Text>(key('ask-question-0')).data,
        'Where is my '
        'passport?',
      );
      expect(tester.widget<Text>(key('ask-question-1')).data, 'Since when?');
      expect(key('ask-source-0-${passport.id}'), findsOneWidget);
      expect(key('ask-kept-1'), findsOneWidget, reason: 'kept, as before');
      expect(store.allEntries(), hasLength(entries), reason: 'not in the log');

      // A new start of the app: another widget tree on the same store.
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpAsk(tester, fake);
      expect(find.text('Since when?'), findsOneWidget);
      expect(key('ask-source-0-${passport.id}'), findsOneWidget);
      await ask(tester, 'Anything else?');
      expect(
        fake.turns.last,
        contains('Q: Where is my passport?'),
        reason: 'a follow-up carries the thread kept',
      );
      expect(key('ask-question-2'), findsOneWidget);

      await tester.tap(key('ask-start-over'));
      await tester.pumpAndSettle();
      expect(key('ask-question-0'), findsNothing);
      expect(store.askThread(), isEmpty);
      await reopen(tester);
      expect(key('ask-question-0'), findsNothing);
      expect(key('ask-start-over'), findsNothing);
    });

    testWidgets('leaves out a Note Hidden from AI after the answer', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      final passport = Notes(store).capture('Passport\nIn the blue folder');
      final booth = Notes(store).capture('Photo booth at the station');
      final fake = FakeProvider(
        answer: (_) =>
            'In the [blue folder](oldbrainfix://note/${passport.id}).',
      );
      reads(fake, [booth, passport]);
      await pumpAsk(tester, fake);
      await ask(tester, 'Where is my passport?');
      expect(key('ask-source-0-${passport.id}'), findsOneWidget);
      expect(key('ask-also-read-0-${booth.id}'), findsOneWidget);

      store.setHiddenFromAi(passport.id, true);
      await reopen(tester);
      expect(key('ask-answer-0'), findsOneWidget, reason: 'the answer stays');
      expect(key('ask-source-0-${passport.id}'), findsNothing);
      expect(key('ask-also-read-0-${booth.id}'), findsOneWidget);
      final kept = store.localSetting(AskThread.askThreadKey) ?? '';
      expect(kept, contains(booth.id));
      expect(kept, isNot(contains(passport.id)));
      await tester.tapOnText(find.textRange.ofSubstring('blue folder'));
      await tester.pumpAndSettle();
      expect(opened, isEmpty, reason: 'its link is words now');
    });

    testWidgets('a link in an answer works after coming back from the '
        'last one, and after the app was in the background', (tester) async {
      store.allowAsking(fakeClaude);
      final passport = Notes(store).capture('Passport\nIn the blue folder');
      final card = Notes(store).capture('ID card\nIn the desk');
      final fake = FakeProvider(
        answer: (_) =>
            'In the [blue folder](oldbrainfix://note/${passport.id}) and '
            'the [desk](oldbrainfix://note/${card.id}).',
      );
      reads(fake, [passport, card]);
      await pumpAsk(tester, fake, linksOpenPages: true);
      await ask(tester, 'Where are my papers?');
      Future<void> follow(Future<void> Function() tap, String id) async {
        await tap();
        await tester.pumpAndSettle();
        expect(find.text('page of $id'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      Future<void> tapText(String text) =>
          tester.tapOnText(find.textRange.ofSubstring(text));
      await follow(() => tapText('blue folder'), passport.id);
      await follow(() => tapText('desk'), card.id);
      await follow(() => tester.tap(key('ask-source-0-${card.id}')), card.id);
      await follow(() => tapText('blue folder'), passport.id);
      // Into the background and back, as a link to the web leaves it.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }
      await follow(() => tapText('desk'), card.id);
      // And after the page was left and opened again.
      await reopen(tester);
      await follow(() => tapText('blue folder'), passport.id);
      await follow(() => tapText('desk'), card.id);
      expect(opened, hasLength(7));
    });
  });

  group('the questions asked (obf-1231)', () {
    FakeProvider echo() => FakeProvider(answer: (q) => 'Answer to $q');

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }

    testWidgets('Up steps to older questions and Down back, through what '
        'was typed to an empty field; typed text does not filter', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      await pumpAsk(tester, echo());
      await ask(tester, 'First?');
      await ask(tester, 'Second?');
      await tester.enterText(key('ask-question'), 'Fi');
      await tester.pump();
      const up = LogicalKeyboardKey.arrowUp;
      const down = LogicalKeyboardKey.arrowDown;
      await press(tester, up);
      expect(field(tester), 'Second?', reason: 'not filtered by "Fi"');
      final selection = tester
          .widget<TextField>(key('ask-question'))
          .controller!
          .selection;
      expect(selection.baseOffset, 'Second?'.length, reason: 'cursor at end');
      await press(tester, up);
      expect(field(tester), 'First?');
      await press(tester, up);
      expect(field(tester), 'First?', reason: 'the oldest');
      await press(tester, down);
      expect(field(tester), 'Second?');
      await press(tester, down);
      expect(field(tester), 'Fi', reason: 'what was typed');
      await press(tester, down);
      expect(field(tester), '', reason: 'the empty field below it');
      await press(tester, down);
      expect(field(tester), '');
      await press(tester, up);
      expect(field(tester), 'Fi');

      // A question picked and changed is what was typed now.
      await press(tester, up);
      await tester.enterText(key('ask-question'), 'Second, again?');
      await tester.pump();
      await press(tester, up);
      expect(field(tester), 'Second?');
      await press(tester, down);
      expect(field(tester), 'Second, again?');

      // Within several lines the arrows move the cursor first.
      await tester.enterText(key('ask-question'), 'Two\nlines');
      await tester.pump();
      await press(tester, up);
      expect(field(tester), 'Two\nlines');
    });

    testWidgets('Earlier questions beside the field lists them, the newest '
        'first, and puts the one picked into the field', (tester) async {
      store.allowAsking(fakeClaude);
      await pumpAsk(tester, echo());
      IconButton history() => tester.widget<IconButton>(key('ask-history'));
      expect(history().onPressed, isNull, reason: 'none asked yet');
      expect(find.byTooltip('Earlier questions'), findsOneWidget);
      await ask(tester, 'First?');
      await ask(tester, 'Second?');
      await ask(tester, 'Second?');
      expect(
        tester.getCenter(key('ask-history')).dx,
        greaterThan(tester.getRect(key('ask-question')).right),
        reason: 'beside the field',
      );
      await tester.tap(key('ask-history'));
      await tester.pumpAndSettle();
      expect(find.text('Earlier questions'), findsOneWidget);
      expect(
        find.descendant(
          of: key('ask-history-0'),
          matching: find.text('Second?'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: key('ask-history-1'),
          matching: find.text('First?'),
        ),
        findsOneWidget,
      );
      expect(key('ask-history-2'), findsNothing, reason: 'a repeat once');
      await tester.tap(key('ask-history-1'));
      await tester.pumpAndSettle();
      expect(key('ask-history-list'), findsNothing);
      expect(field(tester), 'First?');
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(field(tester), '', reason: 'the question picked was typed');
    });

    testWidgets('Start over keeps them, and they stay through leaving the '
        'page', (tester) async {
      store.allowAsking(fakeClaude);
      await pumpAsk(tester, echo());
      await ask(tester, 'Where is my passport?');
      await tester.tap(key('ask-start-over'));
      await tester.pumpAndSettle();
      expect(key('ask-question-0'), findsNothing);
      expect(store.askHistory(), ['Where is my passport?']);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<IconButton>(key('ask-history')).onPressed,
        isNotNull,
      );
      await tester.tap(key('ask-question'));
      await tester.pump();
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(field(tester), 'Where is my passport?');
    });
  });

  group('the chats (obf-1232)', () {
    FakeProvider echo() => FakeProvider(answer: (q) => 'Answer to $q');

    /// An earlier chat of one [question], kept as New chat keeps it.
    void earlier(String question) => store
      ..keepAskThread([
        AskThreadEntry(
          question: question,
          answer: AskAnswer(text: 'Answer to $question', notes: const []),
          provider: fakeClaude.name,
          model: fakeClaude.model,
        ),
      ])
      ..newAskChat();

    List<String> firstQuestions() => [
      for (final chat in store.askChats()) chat.first.question,
    ];

    Future<void> tapAndSettle(WidgetTester tester, String value) async {
      await tester.tap(key(value));
      await tester.pumpAndSettle();
    }

    testWidgets('New chat waits for a thread, Chats for an earlier chat, '
        'and neither shows while a question runs', (tester) async {
      store.allowAsking(fakeClaude);
      final fake = echo();
      await pumpAsk(tester, fake);
      expect(key('ask-new-chat'), findsNothing, reason: 'no thread');
      expect(key('ask-chats'), findsNothing, reason: 'no earlier chat');

      await ask(tester, 'Where is my passport?');
      expect(key('ask-new-chat'), findsOneWidget);
      expect(key('ask-chats'), findsNothing);
      await tapAndSettle(tester, 'ask-new-chat');
      expect(key('ask-chats'), findsOneWidget);

      final hold = Completer<void>();
      fake.holds[fake.sent.length] = hold;
      await tester.enterText(key('ask-question'), 'Where is my key?');
      await tester.tap(key('ask-button'));
      await tester.pump();
      expect(key('ask-new-chat'), findsNothing, reason: 'asking');
      expect(key('ask-chats'), findsNothing, reason: 'asking');
      expect(key('ask-start-over'), findsNothing, reason: 'asking');
      hold.complete();
      await tester.pumpAndSettle();
      expect(key('ask-new-chat'), findsOneWidget);
      expect(key('ask-chats'), findsOneWidget);
      expect(key('ask-start-over'), findsOneWidget);
    });

    testWidgets('New chat keeps the thread under Chats and empties the page; '
        'what is typed stays in the field', (tester) async {
      store.allowAsking(fakeClaude);
      final fake = echo();
      await pumpAsk(tester, fake);
      await ask(tester, 'Where is my passport?');
      await tester.enterText(key('ask-question'), 'And my key?');
      await tester.pump();
      await tapAndSettle(tester, 'ask-new-chat');
      expect(key('ask-question-0'), findsNothing);
      expect(key('ask-new-chat'), findsNothing);
      expect(key('ask-start-over'), findsNothing);
      expect(field(tester), 'And my key?');
      expect(store.askThread(), isEmpty);
      expect(firstQuestions(), ['Where is my passport?']);

      await tester.tap(key('ask-button'));
      await tester.pumpAndSettle();
      expect(
        fake.turns.last,
        isNot(contains('Where is my passport?')),
        reason: 'a new chat carries nothing of the one before',
      );
    });

    testWidgets('Chats lists the earlier chats by their first question, the '
        'one left last first; the one tapped is the thread, the one shown '
        'before goes first', (tester) async {
      store.allowAsking(fakeClaude);
      final fake = echo();
      await pumpAsk(tester, fake);
      await ask(tester, 'First?');
      await ask(tester, 'First, again?');
      await tapAndSettle(tester, 'ask-new-chat');
      await ask(tester, 'Second?');
      await tapAndSettle(tester, 'ask-new-chat');
      await ask(tester, 'Third?');

      await tapAndSettle(tester, 'ask-chats');
      expect(find.text('Chats'), findsWidgets);
      expect(
        find.descendant(of: key('ask-chat-0'), matching: find.text('Second?')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: key('ask-chat-1'), matching: find.text('First?')),
        findsOneWidget,
      );
      expect(key('ask-chat-2'), findsNothing);

      await tapAndSettle(tester, 'ask-chat-1');
      expect(key('ask-chats-list'), findsNothing);
      expect(tester.widget<Text>(key('ask-question-0')).data, 'First?');
      expect(tester.widget<Text>(key('ask-question-1')).data, 'First, again?');
      expect(key('ask-question-2'), findsNothing);
      expect(firstQuestions(), ['Third?', 'Second?']);

      await ask(tester, 'And then?');
      expect(fake.turns.last, contains('Q: First?'));
      expect(
        fake.turns.last,
        isNot(contains('Third?')),
        reason: 'a follow-up carries the chat opened',
      );
    });

    testWidgets('a chat opened from an empty page leaves none behind', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      earlier('Where is my passport?');
      await pumpAsk(tester, echo());
      expect(key('ask-chats'), findsOneWidget);
      await tapAndSettle(tester, 'ask-chats');
      await tapAndSettle(tester, 'ask-chat-0');
      expect(
        tester.widget<Text>(key('ask-question-0')).data,
        'Where is my passport?',
      );
      expect(key('ask-chats'), findsNothing);
      expect(key('ask-new-chat'), findsOneWidget);
      expect(store.askChats(), isEmpty);
    });

    testWidgets('Chats left without a pick changes nothing', (tester) async {
      store.allowAsking(fakeClaude);
      earlier('Where is my passport?');
      await pumpAsk(tester, echo());
      await ask(tester, 'Where is my key?');
      await tapAndSettle(tester, 'ask-chats');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(key('ask-question-0')).data,
        'Where is my '
        'key?',
      );
      expect(firstQuestions(), ['Where is my passport?']);
    });

    testWidgets('Start over drops the open chat only', (tester) async {
      store.allowAsking(fakeClaude);
      earlier('Where is my passport?');
      await pumpAsk(tester, echo());
      await ask(tester, 'Where is my key?');
      await tapAndSettle(tester, 'ask-start-over');
      expect(key('ask-question-0'), findsNothing);
      expect(store.askThread(), isEmpty);
      expect(key('ask-chats'), findsOneWidget);
      expect(firstQuestions(), ['Where is my passport?']);
    });
  });

  group('an answer (#316)', () {
    const answer = '**Tuesday** at 9, see [Dentist](https://example.org/d).';
    FakeProvider dentist() => FakeProvider(answer: (_) => answer);

    testWidgets('offers Copy text, Keep as Note, Add to Note…, Share to '
        'an app and Report answer, in that order', (tester) async {
      store.allowAsking(fakeClaude);
      await pumpAsk(tester, dentist());
      await ask(tester, 'When is the dentist?');
      // In reading order: a button the row wraps onto the next line
      // comes after those above it.
      final at = [
        'ask-copy-0',
        'ask-keep-0',
        'ask-add-to-note-0',
        'ask-share-0',
        'ask-report-0',
      ].map<Offset>((k) => tester.getTopLeft(key(k))).toList();
      int before(Offset a, Offset b) =>
          a.dy != b.dy ? a.dy.compareTo(b.dy) : a.dx.compareTo(b.dx);
      final sorted = [...at]..sort(before);
      expect(at, orderedEquals(sorted));
      expect(find.text('Copy text'), findsOneWidget);
      expect(find.text('Add to Note…'), findsOneWidget);
      expect(find.text('Share to an app'), findsOneWidget);
      expect(find.text('Report answer'), findsOneWidget);
    });

    testWidgets('Copy text puts the answer on the clipboard as Markdown, its '
        'links kept, and says nothing', (tester) async {
      store.allowAsking(fakeClaude);
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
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
      await pumpAsk(tester, dentist());
      await ask(tester, 'When is the dentist?');
      await tester.tap(key('ask-copy-0'));
      await tester.pumpAndSettle();
      expect(copied, [answer]);
      expect(announcements.visible, isNull);
    });

    testWidgets('Share to an app hands the answer with its HTML to the share '
        'sheet; no app taking it is announced', (tester) async {
      store.allowAsking(fakeClaude);
      final dir = Directory.systemTemp.createTempSync('ask-share');
      addTearDown(() => dir.deleteSync(recursive: true));
      final bundles = FakeBundles(dir);
      await pumpAsk(tester, dentist(), bundles: bundles);
      await ask(tester, 'When is the dentist?');
      await tester.tap(key('ask-share-0'));
      await tester.pumpAndSettle();
      final shared = bundles.texts.single;
      expect(shared.text, answer);
      expect(shared.files, isEmpty);
      expect(shared.html, contains('<strong>Tuesday</strong>'));
      expect(shared.html, contains('Dentist'));
      expect(announcements.visible, isNull);

      bundles.shares = false;
      await tester.tap(key('ask-share-0'));
      await tester.pumpAndSettle();
      expect(announcements.visible, 'The answer was not shared.');
    });

    testWidgets('Add to Note… adds the question and the answer to the Note '
        'picked as a Section, where that Note lies, and names it', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      final places = Places(store);
      final health = places.addArea('Health');
      final notes = Notes(store);
      final visits = notes.capture('Dentist visits', place: health.id);
      // An answer is a Plain Note: no list is offered (obf-1236).
      Checklists(store)
          .make(notes.capture('Dentist checklist', place: health.id).id);
      await pumpAsk(tester, dentist());
      await ask(tester, 'When is the dentist?');
      final before = notes.all().length;
      await tester.tap(key('ask-add-to-note-0'));
      await tester.pumpAndSettle();
      expect(find.text('Add to Note…'), findsWidgets);
      expect(find.textContaining('Dentist checklist'), findsNothing);
      await unfoldMergeInto(tester);
      await tester.tap(find.text('Dentist visits').last);
      await tester.pumpAndSettle();
      final sections = notes.sections(visits.id);
      expect(sections, hasLength(1));
      expect(
        sections.single.text,
        'When is the dentist?\n\n$answer',
        reason: 'what Keep as Note keeps',
      );
      expect(sections.single.textFormat, TextFormats.markdown);
      expect(notes.byId(visits.id)!.place, health.id);
      expect(notes.all(), hasLength(before), reason: 'nothing in Unsorted');
      expect(store.recentlyAddedTo.first, visits.id);
      // The page stays, names the Note and opens it; Keep as Note stays.
      expect(key('ask-keep-0'), findsOneWidget);
      expect(find.text('Added to “Dentist visits”'), findsOneWidget);
      await tester.tap(key('ask-added-0'));
      await tester.pumpAndSettle();
      expect(opened, [AppLink(AppLinkKind.note, visits.id)]);
    });

    testWidgets('Add to Note… left without a pick changes nothing', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      Notes(store).capture('Dentist visits');
      await pumpAsk(tester, dentist());
      await ask(tester, 'When is the dentist?');
      final before = Notes(store).all().map((n) => n.text).toList();
      await tester.tap(key('ask-add-to-note-0'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(Notes(store).all().map((n) => n.text).toList(), before);
      expect(key('ask-added-0'), findsNothing);
    });
  });

  group('Report answer (obf-1193)', () {
    testWidgets('opens a mail to the developer holding the question, the '
        'answer, the provider, the model and the version, nothing else', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      await pumpAsk(tester, FakeProvider(answer: (_) => '**Tuesday** at 9.'));
      await ask(tester, 'When is the dentist?');
      await tester.tap(key('ask-report-0'));
      await tester.pumpAndSettle();
      final mail = mailed.single;
      expect(mail.scheme, 'mailto');
      expect(mail.path, 'taum@tuta.io');
      expect(mail.queryParameters.keys, unorderedEquals(['subject', 'body']));
      expect(
        mail.queryParameters['subject'],
        'Old Brain Fix: an answer of Ask',
      );
      expect(
        mail.queryParameters['body'],
        'Question:\nWhen is the dentist?\n\n'
        'Answer:\n**Tuesday** at 9.\n\n'
        'Provider: Anthropic\n'
        'Model: claude-opus-5-5\n'
        'Version: 1.0.0+7',
      );
      expect(announcements.visible, isNull);
    });

    testWidgets('cuts a long answer with "…" so that the link stays short, '
        'and the mail says so', (tester) async {
      store.allowAsking(fakeClaude);
      final long = List.filled(150, 'Zähne über Öl').join(' ');
      await pumpAsk(tester, FakeProvider(answer: (_) => long));
      await ask(tester, 'When is the dentist?');
      await tester.tap(key('ask-report-0'));
      await tester.pumpAndSettle();
      final mail = mailed.single;
      expect(mail.toString().length, lessThanOrEqualTo(1800));
      final body = mail.queryParameters['body']!;
      expect(body, startsWith('Question:\nWhen is the dentist?\n\nAnswer:\n'));
      expect(
        body,
        endsWith(
          '\n\nThe answer is cut to fit into this mail.\n\n'
          'Provider: Anthropic\n'
          'Model: claude-opus-5-5\n'
          'Version: 1.0.0+7',
        ),
      );
      final start = body.indexOf('Answer:\n') + 'Answer:\n'.length;
      final end = body.indexOf('\n\nThe answer is cut');
      final kept = body.substring(start, end);
      expect(kept, endsWith('…'));
      final words = kept.substring(0, kept.length - 1);
      expect(words, isNotEmpty);
      expect(long, startsWith(words));
      expect(words.length, lessThan(long.length));
    });

    test('a long question in another script is cut too, the link still '
        'within its limit', () {
      final question = List.filled(400, 'Когда').join(' ');
      final answer = List.filled(400, 'зубной врач').join(' ');
      final mail = askReportMail(
        question: question,
        answer: answer,
        provider: 'Anthropic',
        model: 'claude-opus-5-5',
        version: '1.0.0+7',
      );
      expect(mail.toString().length, lessThanOrEqualTo(1800));
      final body = mail.queryParameters['body']!;
      final asked = body.substring(
        'Question:\n'.length,
        body.indexOf('\n\nAnswer:\n'),
      );
      expect(asked, endsWith('…'));
      expect(question, startsWith(asked.substring(0, asked.length - 1)));
      expect(body, contains('The answer is cut to fit into this mail.'));
      expect(body, endsWith('Version: 1.0.0+7'));
    });

    testWidgets('no mail app taking it is announced at the top', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      mailOpens = false;
      await pumpAsk(tester, FakeProvider(answer: (_) => 'Tuesday.'));
      await ask(tester, 'When is the dentist?');
      await tester.tap(key('ask-report-0'));
      await tester.pumpAndSettle();
      expect(mailed, hasLength(1));
      expect(announcements.visible, 'The answer was not reported.');
    });
  });

  group('the thread (#315)', () {
    FakeProvider echo() => FakeProvider(answer: (q) => 'Answer to $q');

    testWidgets('holds the questions, the oldest first, above the field', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      await pumpAsk(tester, echo());
      await ask(tester, 'Where is my passport?');
      await ask(tester, 'And which drawer?');
      double top(String value) => tester.getTopLeft(key(value)).dy;
      expect(top('ask-question-0'), lessThan(top('ask-answer-0')));
      expect(top('ask-answer-0'), lessThan(top('ask-question-1')));
      expect(top('ask-question-1'), lessThan(top('ask-answer-1')));
      expect(top('ask-answer-1'), lessThan(top('ask-question')));
      expect(
        tester.widget<Text>(key('ask-question-1')).data,
        'And which drawer?',
      );
    });

    testWidgets('a question stands at the right in its bubble, at the '
        'answers\' size, the answer under it at the left (obf-1230)', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      await pumpAsk(
        tester,
        echo(),
        theme: lookTheme(Brightness.light, textSize: TextSize.largest),
      );
      await ask(tester, 'Where is my passport?');
      final bubble = tester.getRect(key('ask-bubble-0'));
      final answer = tester.getRect(key('ask-answer-0'));
      final thread = tester.getRect(key('ask-thread'));
      expect(bubble.right, thread.right - 16, reason: 'at the right');
      expect(answer.left, thread.left + 16, reason: 'at the left');
      expect(bubble.left, greaterThan(answer.left));
      expect(bubble.bottom, lessThanOrEqualTo(answer.top), reason: 'above');
      expect(
        tester.getRect(key('ask-edit-0')).right,
        lessThanOrEqualTo(bubble.left),
        reason: 'Edit beside it',
      );
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: key('ask-bubble-0'),
          matching: find.byType(DecoratedBox),
        ),
      );
      final scheme = lookTheme(Brightness.light).colorScheme;
      expect((box.decoration as BoxDecoration).color, scheme.primaryContainer);
      RenderParagraph words(Finder of) => tester.renderObject(
        find.descendant(of: of, matching: find.byType(RichText)).first,
      );
      final question = words(key('ask-question-0'));
      final answered = words(key('ask-answer-0'));
      expect(question.text.style?.fontSize, isNotNull);
      expect(question.text.style?.fontSize, answered.text.style?.fontSize);
      expect(question.textScaler, answered.textScaler);
      expect(question.textScaler.scale(10), closeTo(13, 0.01));
    });

    test('the bubble\'s words keep 4.5:1 to it, light and dark', () {
      double contrast(Color a, Color b) {
        final (x, y) = (a.computeLuminance(), b.computeLuminance());
        return (max(x, y) + 0.05) / (min(x, y) + 0.05);
      }

      for (final brightness in Brightness.values) {
        final scheme = lookTheme(brightness).colorScheme;
        expect(
          contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
          greaterThanOrEqualTo(4.5),
          reason: '$brightness',
        );
      }
    });

    testWidgets('Edit puts a question into the field, the cursor at its end, '
        'to ask it again after the others; the thread keeps it', (
      tester,
    ) async {
      store.allowAsking(fakeClaude);
      final fake = echo();
      await pumpAsk(tester, fake);
      await ask(tester, 'Where is my passport?');
      await ask(tester, 'And which drawer?');
      expect(
        find.descendant(
          of: key('ask-edit-0'),
          matching: find.byIcon(Icons.edit_outlined),
        ),
        findsOneWidget,
      );
      await tester.tap(key('ask-edit-0'));
      await tester.pumpAndSettle();
      final typed = tester.widget<TextField>(key('ask-question')).controller!;
      expect(typed.text, 'Where is my passport?');
      expect(
        typed.selection,
        const TextSelection.collapsed(offset: 'Where is my passport?'.length),
      );
      expect(
        tester.widget<TextField>(key('ask-question')).focusNode?.hasFocus,
        isTrue,
      );
      await tester.enterText(key('ask-question'), 'Where is my old passport?');
      await tester.tap(key('ask-button'));
      await tester.pumpAndSettle();
      expect(fake.questions.last, 'Where is my old passport?');
      expect(
        fake.turns.last,
        allOf(
          contains('Q: Where is my passport?'),
          contains('Q: And which drawer?'),
        ),
        reason: 'asked after the whole thread',
      );
      expect(
        tester.widget<Text>(key('ask-question-2')).data,
        'Where is my old passport?',
      );
      expect(field(tester), isEmpty);
    });

    testWidgets('while a question runs, Edit waits', (tester) async {
      store.allowAsking(fakeClaude);
      final fake = FakeProvider();
      await pumpAsk(tester, fake);
      await ask(tester, 'Where is my passport?');
      final hold = Completer<void>();
      fake.holds[fake.sent.length] = hold;
      await tester.enterText(key('ask-question'), 'And which drawer?');
      await tester.tap(key('ask-button'));
      await tester.pump();
      expect(tester.widget<TextButton>(key('ask-edit-0')).onPressed, isNull);
      hold.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(key('ask-edit-0')).onPressed, isNotNull);
    });

    testWidgets('a question asked scrolls the thread to it, the field '
        'staying under it', (tester) async {
      store.allowAsking(fakeClaude);
      final long = List.filled(30, 'The passport is in the blue folder.');
      await pumpAsk(
        tester,
        FakeProvider(answer: (_) => long.join(' ')),
        size: const Size(400, 800),
      );
      for (final question in ['First?', 'Second?', 'Third?', 'Fourth?']) {
        await ask(tester, question);
      }
      final fieldTop = tester.getTopLeft(key('ask-question')).dy;
      final newest = tester.getTopLeft(key('ask-question-3')).dy;
      expect(newest, greaterThan(0));
      expect(newest, lessThan(fieldTop));
      final first = key('ask-question-0');
      if (first.evaluate().isNotEmpty) {
        expect(tester.getBottomLeft(first).dy, lessThan(80));
      }
    });
  });

  group('failures', () {
    testWidgets('a question not answered goes back into the field, and '
        'its cause and fix stay under it until it is asked again (#317)', (
      tester,
    ) async {
      final t = lookupAppLocalizations(const Locale('en'));
      store.allowAsking(fakeClaude);
      final fake = FakeProvider();
      await pumpAsk(tester, fake);
      final kinds = <(void Function(), String, String, String)>[
        (
          () => fake.fails(401, {
            'error': {'message': 'invalid x-api-key'},
          }),
          'Anthropic refused the API key.',
          'Check the API key under Provider, the gear at the top of Ask.',
          'the API key was refused: invalid x-api-key',
        ),
        (
          () => fake.fails(404, {
            'error': {'message': 'model not found'},
          }),
          t.phoneAskProviderFailed('Anthropic'),
          t.phoneAskProviderFix,
          'HTTP 404: model not found',
        ),
        (
          () => fake.broken = noNetwork,
          'No answer came from Anthropic.',
          t.phoneAskNoReplyFix,
          'no reply: SocketException: Connection refused',
        ),
        (
          () => fake.fails(200, '<html>'),
          t.phoneAskUnreadable('Anthropic'),
          t.phoneAskUnreadableFix,
          'the reply could not be read',
        ),
        (
          () {
            for (var i = 0; i < maxAskRounds; i++) {
              fake.tool('find_notes', {
                'words': ['passport'],
              });
            }
          },
          t.phoneAskTooManyRounds,
          t.phoneAskNarrowerFix,
          'the model called tools more than $maxAskRounds times',
        ),
        (
          () => fake.fails(200, {
            'content': <Object?>[],
            'stop_reason': 'refusal',
          }),
          t.phoneAskRefused,
          t.phoneAskOtherWordsFix,
          'the model declined to answer',
        ),
      ];
      for (final (fail, cause, fix, details) in kinds) {
        fake
          ..replies.clear()
          ..broken = null;
        fail();
        await ask(tester, 'Where?');
        expect(field(tester), 'Where?', reason: cause);
        expect(
          tester.widget<Text>(key('ask-failure')).data,
          cause,
          reason: cause,
        );
        expect(
          tester.widget<Text>(key('ask-failure-fix')).data,
          fix,
          reason: cause,
        );
        expect(
          tester.widget<Text>(key('ask-failure-question')).data,
          'Where?',
          reason: 'under its question: $cause',
        );
        expect(announcements.visible, isNull, reason: 'not at the top: $cause');
        // Nothing to copy, keep, add or share under a failure (#316).
        for (final action in ['Copy text', 'Keep as Note', 'Add to Note…']) {
          expect(find.text(action), findsNothing, reason: '$cause: $action');
        }
        expect(find.text('Share to an app'), findsNothing, reason: cause);
        // It stays while the user does something else.
        await tester.enterText(key('ask-question'), 'Where now?');
        await tester.pump(const Duration(minutes: 1));
        expect(find.text(cause), findsOneWidget, reason: 'stays: $cause');
        await tester.tap(key('ask-failure-details'));
        await tester.pumpAndSettle();
        expect(find.textContaining(details), findsOneWidget, reason: cause);
        expect(find.text('Report'), findsOneWidget, reason: cause);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        await tester.enterText(key('ask-question'), '');
      }

      // Asked again, the failure goes and the answer shows.
      fake
        ..replies.clear()
        ..broken = null
        ..answer = (_) => 'In the blue folder.';
      await ask(tester, 'Where?');
      expect(key('ask-failure'), findsNothing);
      expect(find.text('In the blue folder.'), findsOneWidget);
    });

    testWidgets('while a question runs, the status line says whom it asks '
        'and how many Notes were read, and Stop puts it back, ends it at '
        'its next round and drops what comes after (#317)', (tester) async {
      store.allowAsking(fakeClaude);
      final note = Notes(store).capture('Passport\nIn the blue folder');
      final fake = FakeProvider(answer: (_) => 'Too late.')
        ..tool('find_notes', {
          'words': ['passport'],
        })
        ..tool('read_note', {'id': note.id})
        ..tool('find_notes', {
          'words': ['folder'],
        });
      final first = Completer<void>();
      final third = Completer<void>();
      fake.holds
        ..[0] = first
        ..[2] = third;
      await pumpAsk(tester, fake);
      await tester.enterText(key('ask-question'), 'Where is my passport?');
      await tester.tap(key('ask-button'));
      await tester.pump();
      expect(tester.widget<Text>(key('ask-status')).data, 'Asking Anthropic…');
      expect(find.text('Where is my passport?'), findsOneWidget);
      first.complete();
      await tester.pump();
      await tester.pump();
      expect(fake.sent, hasLength(3));
      expect(
        tester.widget<Text>(key('ask-status')).data,
        'Asking Anthropic… 1 Note read',
      );
      expect(key('ask-stop'), findsOneWidget);

      await tester.tap(key('ask-stop'));
      await tester.pump();
      expect(key('ask-status'), findsNothing);
      expect(field(tester), 'Where is my passport?');
      expect(key('ask-failure'), findsNothing, reason: 'the user stopped it');
      third.complete();
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(
        fake.sent,
        hasLength(3),
        reason: 'stopped at its next round: no more is sent',
      );
      expect(find.text('Too late.'), findsNothing, reason: 'dropped');
      expect(key('ask-answer-0'), findsNothing);
      expect(key('ask-failure'), findsNothing, reason: 'no failure either');
    });

    testWidgets('a question still running when the page is left stops at '
        'its next round', (tester) async {
      store.allowAsking(fakeClaude);
      final fake = FakeProvider()
        ..tool('find_notes', {
          'words': ['passport'],
        })
        ..tool('find_notes', {
          'words': ['folder'],
        });
      final first = Completer<void>();
      fake.holds[0] = first;
      await pumpAsk(tester, fake);
      await tester.enterText(key('ask-question'), 'Where is my passport?');
      await tester.tap(key('ask-button'));
      await tester.pump();
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      first.complete();
      await tester.pump();
      await tester.pump();
      expect(fake.sent, hasLength(1), reason: 'no Notes sent after leaving');
    });
  });

  /// Scrolls Settings to [finder] and taps it.
  Future<void> tapInSettings(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> startApp(WidgetTester tester, {FakeSecrets? secrets}) async {
    tester.view.physicalSize = const Size(2400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        announcements: announcements,
        secrets: secrets ?? FakeSecrets(),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Ask (experimental)', () {
    testWidgets('is off at first: no Ask on the Dashboard', (tester) async {
      await startApp(tester);
      await showDashboard(tester);
      expect(store.askOn, isFalse);
      expect(key('ask'), findsNothing);
      expect(find.byTooltip('Ask'), findsNothing);
    });

    testWidgets('is switched on in Settings in Advanced only, found by the '
        'search, and shows Ask on the Dashboard at once, with no '
        'computer paired', (tester) async {
      // Never chosen is Advanced.
      await startApp(tester);
      await openSettingsPage(tester, SettingsPage.other);
      final askSwitch = find.byKey(
        const ValueKey('askOn'),
        skipOffstage: false,
      );
      expect(askSwitch, findsOneWidget);
      expect(find.text('Ask (experimental)', skipOffstage: false), findsOne);

      // The search on the first page finds it, its hit opens it here
      // (obf-1284).
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: key('settingsSearch'),
          matching: find.byType(TextField),
        ),
        'experimental',
      );
      await tester.pumpAndSettle();
      final hit = find.widgetWithText(ListTile, 'Ask (experimental)');
      expect(hit, findsOneWidget, reason: 'the search finds it');
      expect(key('settingsSearchNothing'), findsNothing);
      await tester.tap(hit);
      await tester.pumpAndSettle();
      await tapInSettings(tester, askSwitch);
      expect(store.askOn, isTrue);
      expect(store.allEntries(), isEmpty, reason: 'a setting of this Device');

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(store.pairedDevices(), isEmpty);
      expect(key('ask'), findsOneWidget);

      // Switched on, it stays on in Simple, its provider on the Ask
      // page's ⚙, not here (obf-1285); switched off there, the group
      // goes.
      store.advanced = false;
      await openSettingsPage(tester, SettingsPage.other);
      expect(askSwitch, findsOneWidget);
      expect(
        find.byKey(const ValueKey('ask-provider'), skipOffstage: false),
        findsNothing,
      );
      await tapInSettings(tester, askSwitch);
      expect(store.askOn, isFalse);
      expect(askSwitch, findsNothing);
    });
  });

  testWidgets('in the app, links of a thread kept open their Notes, one '
      'after the other (obf-1228)', (tester) async {
    store
      ..askOn = true
      ..allowAsking(fakeClaude);
    final passport = Notes(store).capture('Passport\nIn the blue folder');
    final card = Notes(store).capture('ID card\nIn the desk');
    store.keepAskThread([
      AskThreadEntry(
        question: 'Where are my papers?',
        answer: AskAnswer(
          text:
              'In the [blue folder](oldbrainfix://note/${passport.id}) and '
              'the [desk](oldbrainfix://note/${card.id}).',
          notes: [passport.id, card.id],
          read: [passport.id, card.id],
        ),
        provider: fakeClaude.name,
        model: fakeClaude.model,
      ),
    ]);
    final secrets = FakeSecrets();
    final bot = AskBot(protocol: fakeClaude.protocol).withProvider(fakeClaude);
    secrets.kept['ask-bot'] = jsonEncode(bot.toJson());
    await startApp(tester, secrets: secrets);
    tester.view.physicalSize = const Size(411, 860);
    await tester.pumpAndSettle();
    await showDashboard(tester);
    await revealOnDashboard(tester, key('ask'));
    await tester.tap(key('ask'));
    await tester.pumpAndSettle();
    expect(key('ask-answer-0'), findsOneWidget);
    await tester.tap(key('ask-question'));
    await tester.pumpAndSettle();
    for (final (text, id) in [
      ('blue folder', passport.id),
      ('desk', card.id),
      ('blue folder', passport.id),
    ]) {
      await tester.ensureVisible(key('ask-answer-0'));
      await tester.pumpAndSettle();
      await tester.tapOnText(find.textRange.ofSubstring(text));
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('note-text')),
        findsOneWidget,
        reason: 'the Note editor of $id',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(key('ask-answer-0'), findsOneWidget);
    }
    await tester.tap(key('ask-source-0-${card.id}'));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('note-text')), findsOneWidget);
  });

  group('the provider (obf-1192)', () {
    /// The provider's page from the ⚙ on the Ask page (obf-1285).
    Future<void> openProvider(WidgetTester tester) async {
      await showDashboard(tester);
      await tester.tap(key('ask'));
      await tester.pumpAndSettle();
      await tester.tap(key('ask-settings'));
      await tester.pumpAndSettle();
      expect(key('ask-bot'), findsOneWidget);
    }

    testWidgets('opens from the ⚙ on the Ask page; its key is hidden as '
        'typed until shown, and the entry goes to the secure storage, '
        'never into the log', (tester) async {
      store.askOn = true;
      final secrets = FakeSecrets();
      await startApp(tester, secrets: secrets);
      await openProvider(tester);

      expect(find.text('Anthropic (Claude)'), findsOneWidget);
      expect(key('ask-bot-url'), findsNothing, reason: 'Anthropic\'s own');
      expect(key('ask-bot-thinks'), findsNothing);
      await tester.enterText(key('ask-bot-key'), 'sk-secret');
      await tester.pump();
      TextField keyField() => tester.widget<TextField>(key('ask-bot-key'));
      expect(keyField().obscureText, isTrue, reason: 'hidden as typed');
      await tester.tap(key('ask-bot-key-show'));
      await tester.pump();
      expect(keyField().obscureText, isFalse);
      await tester.tap(key('ask-bot-key-show'));
      await tester.pump();
      expect(keyField().obscureText, isTrue);
      expect(
        find.text(
          'The key stays on this phone, in its secure storage: it is not '
          'synced and is in no Backup.',
        ),
        findsOneWidget,
      );
      // Kept a moment after typing.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(
        jsonDecode(secrets.kept['ask-bot']!),
        containsPair('anthropic', containsPair('key', 'sk-secret')),
      );

      // An OpenAI-compatible provider has its address, which says what
      // it may be, and "Let the model think".
      await tester.tap(key('ask-bot-openai'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(key('ask-bot-key')).controller?.text,
        isEmpty,
        reason: 'its own key',
      );
      await tester.enterText(key('ask-bot-url'), 'http://example.org/v1');
      await tester.pump();
      expect(
        find.text(
          'Use an https:// address; http:// only on this phone or the home '
          'network.',
        ),
        findsOneWidget,
      );
      await tester.enterText(
        key('ask-bot-url'),
        'http://192.168.1.20:11434/v1',
      );
      await tester.enterText(key('ask-bot-model'), 'qwen3');
      await tester.pump();
      expect(find.textContaining('Use an https:// address'), findsNothing);
      await tester.tap(key('ask-bot-thinks'));
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(key('ask-settings'), findsOneWidget, reason: 'the Ask page');
      final kept = jsonDecode(secrets.kept['ask-bot']!) as Map;
      expect(kept['protocol'], 'openai');
      expect(kept['openai'], {
        'key': '',
        'model': 'qwen3',
        'protocol': 'openai',
        'thinks': true,
        'url': 'http://192.168.1.20:11434/v1',
      });
      expect(
        kept['anthropic'],
        containsPair('key', 'sk-secret'),
        reason: 'the other protocol keeps what was typed for it',
      );
      expect(store.allEntries(), isEmpty, reason: 'never in the log');

      // Opened again, the fields show what was kept, Anthropic's too.
      await tester.tap(key('ask-settings'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(key('ask-bot-model')).controller?.text,
        'qwen3',
      );
      await tester.tap(key('ask-bot-anthropic'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(key('ask-bot-key')).controller?.text,
        'sk-secret',
      );
    });

    testWidgets('a secure storage that keeps nothing is announced at the '
        'top', (tester) async {
      store.askOn = true;
      final secrets = FakeSecrets()..refuses = true;
      await startApp(tester, secrets: secrets);
      await openProvider(tester);
      await tester.enterText(key('ask-bot-key'), 'sk-secret');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(
        announcements.visible,
        'The provider could not be kept on this phone.',
      );
    });
  });

  group('changes by Ask (obf-1288)', () {
    testWidgets('are off at first; Read only and May change Notes stand over '
        'the question field, one tap picks, kept in the secure storage; the '
        'provider\'s page has no switch (obf-1346)', (tester) async {
      store.askOn = true;
      final secrets = FakeSecrets();
      await startApp(tester, secrets: secrets);
      await showDashboard(tester);
      await tester.tap(key('ask'));
      await tester.pumpAndSettle();
      Finder changes({required bool on}) => find.byWidgetPredicate(
        (w) => w is SegmentedButton<bool> && w.selected.single == on,
      );
      Object? kept() =>
          (jsonDecode(secrets.kept['ask-bot']!) as Map)['mayChange'];
      expect(find.text('Read only'), findsOneWidget);
      expect(changes(on: false), findsOneWidget);

      await tester.tap(find.text('May change Notes'));
      await tester.pumpAndSettle();
      expect(changes(on: true), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing, reason: 'no popup');
      expect(kept(), isTrue);
      // Anthropic needs no larger context.
      expect(key('ask-changes-context'), findsNothing);

      await tester.tap(key('ask-settings'));
      await tester.pumpAndSettle();
      expect(key('ask-bot-changes'), findsNothing);
      expect(find.text('Let Ask change your Notes'), findsNothing);
      expect(find.byType(Switch), findsNothing, reason: 'Anthropic');
      await tester.tap(key('ask-bot-openai'));
      await tester.pumpAndSettle();
      expect(
        find.byType(Switch),
        findsOneWidget,
        reason: 'Let the model think',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();

      // An OpenAI-compatible provider: the note on its context, while on.
      expect(changes(on: true), findsOneWidget);
      expect(key('ask-changes-context'), findsOneWidget);
      expect(
        find.textContaining('OLLAMA_CONTEXT_LENGTH=16384'),
        findsOneWidget,
      );
      await tester.tap(find.text('Read only'));
      await tester.pumpAndSettle();
      expect(changes(on: false), findsOneWidget);
      expect(key('ask-changes-context'), findsNothing);
      expect(kept(), isFalse);
    });

    testWidgets('off, the model is offered no change tool, and one it '
        'calls changes nothing', (tester) async {
      store.allowAsking(fakeClaude);
      final milk = Notes(store).capture('Milk');
      final claude = FakeProvider()
        ..tool('edit_note', {'id': milk.id, 'text': 'Oat milk'});
      await pumpAsk(tester, claude);
      await ask(tester, 'Make it oat milk');
      final tools = [
        for (final t
            in (jsonDecode(claude.sent.first.body) as Map)['tools'] as List)
          (t as Map)['name'],
      ];
      expect(tools, isNot(contains('edit_note')));
      expect(store.aiTask, isNull);
      expect(key('ask-changes-waiting'), findsNothing);
      expect(Notes(store).byId(milk.id)?.text, 'Milk');
    });

    /// The Ask page of a phone whose Ask may change Notes.
    Future<void> pumpChanging(
      WidgetTester tester,
      FakeProvider claude, {
      Locale locale = const Locale('en'),
      Size size = const Size(1200, 3600),
      ThemeData? theme,
    }) {
      store.allowAsking(fakeClaude);
      final bots = AskBotStore(FakeSecrets())
        ..keep(AskBot(anthropic: fakeClaude).allowChanges(true));
      return pumpAsk(
        tester,
        claude,
        bots: bots,
        locale: locale,
        size: size,
        theme: theme,
      );
    }

    Future<void> press(WidgetTester tester, String name) async {
      await tester.ensureVisible(key(name));
      await tester.pumpAndSettle();
      await tester.tap(key(name));
      await tester.pumpAndSettle();
    }

    testWidgets('on, a change stands under its answer, Inspect shows it '
        'line by line, and Accept keeps it (obf-1418)', (tester) async {
      final milk = Notes(store).capture('Milk');
      final claude = FakeProvider()
        // Read first, as a change needs (obf-1345).
        ..tool('read_note', {'id': milk.id})
        ..tool('edit_note', {'id': milk.id, 'text': 'Oat milk'});
      await pumpChanging(tester, claude);
      await ask(tester, 'Make it oat milk');
      final body = jsonDecode(claude.sent.first.body) as Map;
      expect([
        for (final t in body['tools'] as List) (t as Map)['name'],
      ], containsAll(['edit_note', 'make_login', 'set_favourite']));
      expect(((body['system'] as List).first as Map)['text'], askChangeSystem);
      expect(Notes(store).byId(milk.id)?.text, 'Milk', reason: 'waits');
      expect(key('ask-changed-0'), findsOneWidget);
      expect(find.text('1 change, kept once you accept it'), findsOneWidget);
      expect(
        key('ask-changes-waiting'),
        findsNothing,
        reason: 'it is under the newest answer',
      );
      expect(find.text('Texts changed'), findsNothing);

      await press(tester, 'ask-inspect-0');
      expect(find.text('Texts changed'), findsOneWidget);
      expect(find.text('− Milk'), findsOneWidget);
      expect(find.text('+ Oat milk'), findsOneWidget);
      expect(key('ask-accept-0-0'), findsNothing, reason: 'the only change');

      // Both versions beside each other (obf-1421).
      await press(tester, 'side-by-side-${milk.id}');
      expect(find.byType(SideBySideScreen), findsOneWidget);
      expect(find.text('Before'), findsOneWidget);
      expect(find.text('After'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('− Milk')).dy,
        tester.getTopLeft(find.text('+ Oat milk')).dy,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();

      await press(tester, 'ask-accept-0');
      expect(announcements.visible, 'The changes by Ask were kept.');
      expect(Notes(store).byId(milk.id)?.text, 'Oat milk');
      expect(key('ask-changed-0'), findsNothing);
    });

    testWidgets('a symbol and a colour are said by the names of the picker, '
        'an emoji as itself (obf-1426)', (tester) async {
      final places = Places(store);
      final garden = places.addArea('Garten');
      final beds = places.addTopic(garden.id, 'Beete');
      final claude = FakeProvider()
        ..tool('set_area_colour', {'id': garden.id, 'colour': '2E7D32'})
        ..tool('set_area_icon', {'id': garden.id, 'icon': 'car'})
        ..tool('set_topic_icon', {'id': beds.id, 'icon': '🌱'});
      await pumpChanging(tester, claude, locale: const Locale('de'));
      await ask(tester, 'Mach den Garten grün');
      await press(tester, 'ask-inspect-0');
      final t = lookupAppLocalizations(const Locale('de'));
      expect(find.textContaining(t.areaColourName('c2E7D32')), findsOneWidget);
      expect(find.textContaining(t.iconName('car')), findsOneWidget);
      expect(find.textContaining('🌱'), findsOneWidget);
    });

    for (final pictograms in [false, true]) {
      testWidgets('on a narrow phone, in German, with Fat fingers'
          '${pictograms ? ' and Pictograms' : ''}, the changes fit and are '
          'kept (obf-1418)', (tester) async {
        final milk = Notes(store).capture('Milch');
        final bread = Notes(store).capture('Brot');
        final claude = FakeProvider()
          ..tool('read_note', {'id': milk.id})
          ..tool('read_note', {'id': bread.id})
          ..tool('edit_note', {
            'id': milk.id,
            'text': 'Hafermilch ohne Zucker aus dem Laden neben der Schule',
          })
          ..tool('edit_note', {'id': bread.id, 'text': 'Roggenbrot'});
        tester.platformDispatcher.textScaleFactorTestValue = fatFingersScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // Anything too wide for the page fails the test by itself.
        await pumpChanging(
          tester,
          claude,
          locale: const Locale('de'),
          size: const Size(360, 720),
          theme: lookTheme(
            Brightness.light,
            fatFingers: true,
            pictograms: pictograms,
          ),
        );
        await ask(tester, 'Ändere beide');
        // The answers keep room, the settings row at their end.
        expect(tester.getSize(key('ask-thread')).height, greaterThan(200));
        // Held sideways, Ask stands beside its field.
        tester.view.physicalSize = const Size(720, 360);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(key('ask-button')).dx,
          greaterThan(tester.getTopRight(key('ask-question')).dx),
        );
        expect(tester.getSize(key('ask-thread')).height, greaterThan(70));
        tester.view.physicalSize = const Size(360, 720);
        await tester.pumpAndSettle();
        // The keyboard opens: still nothing too high for the page.
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpAndSettle();
        await press(tester, 'ask-inspect-0');
        await press(tester, 'ask-accept-0-1');
        expect(Notes(store).byId(bread.id)?.text, 'Roggenbrot');
        await press(tester, 'ask-accept-0');
        expect(Notes(store).byId(milk.id)?.text, startsWith('Hafermilch'));
      });
    }

    testWidgets('one change of an answer is accepted, the other rejected '
        '(obf-1418)', (tester) async {
      final milk = Notes(store).capture('Milk');
      final bread = Notes(store).capture('Bread');
      final claude = FakeProvider()
        ..tool('read_note', {'id': milk.id})
        ..tool('read_note', {'id': bread.id})
        ..tool('edit_note', {'id': milk.id, 'text': 'Oat milk'})
        ..tool('edit_note', {'id': bread.id, 'text': 'Rye bread'});
      await pumpChanging(tester, claude);
      await ask(tester, 'Change both');
      expect(find.text('2 changes, kept once you accept them'), findsOneWidget);
      await press(tester, 'ask-inspect-0');
      await press(tester, 'ask-accept-0-1');
      expect(Notes(store).byId(bread.id)?.text, 'Rye bread');
      expect(Notes(store).byId(milk.id)?.text, 'Milk');
      expect(find.text('1 change, kept once you accept it'), findsOneWidget);
      await press(tester, 'ask-reject-0');
      expect(Notes(store).byId(milk.id)?.text, 'Milk');
      expect(store.aiTask, isNull);
      expect(key('ask-changed-0'), findsNothing);
    });

    testWidgets('a planted Area and a schedule are said in the words of the '
        'app, not as stored (obf-1418)', (tester) async {
      Places(store).plantStarterSet({starterSet.first.slug});
      final area = Places(store).areas().single;
      final milk = Notes(store).capture('Milch');
      final claude = FakeProvider()
        ..tool('read_note', {'id': milk.id})
        ..tool('file_note', {'id': milk.id, 'place': area.id})
        ..tool('add_routine', {
          'note': milk.id,
          'start': '2026-01-05',
          'times': ['08:00'],
          'rule': null,
        });
      await pumpChanging(tester, claude, locale: const Locale('de'));
      await ask(tester, 'Sortiere die Milch ein');
      await press(tester, 'ask-inspect-0');
      final de = lookupAppLocalizations(const Locale('de'));
      expect(areaName(de, area), isNot(area.name));
      expect(find.textContaining(areaName(de, area)), findsOneWidget);
      expect(find.textContaining('${de.sessionSchedule}: '), findsOneWidget);
      expect(find.textContaining('scheduleVersion'), findsNothing);
      expect(find.textContaining('2026-01-05'), findsNothing);
    });

    testWidgets('a long change is cut until Show all, and its lines are '
        'never wrapped (obf-1418)', (tester) async {
      final list = Notes(store).capture('One');
      final long = 'word ' * 60;
      final claude = FakeProvider()
        ..tool('read_note', {'id': list.id})
        ..tool('edit_note', {
          'id': list.id,
          'text': [for (var i = 0; i < 12; i++) 'line $i $long'].join('\n'),
        });
      await pumpChanging(tester, claude);
      await ask(tester, 'Write twelve lines');
      await press(tester, 'ask-inspect-0');
      expect(find.textContaining('line 4'), findsOneWidget);
      expect(find.textContaining('line 9'), findsNothing);
      expect(find.text('Show all (7 more lines)'), findsOneWidget);
      await press(tester, 'ask-show-all-${list.id}');
      final nine = find.textContaining('line 9');
      expect(nine, findsOneWidget);
      expect(tester.getSize(nine).height, lessThan(40), reason: 'one line');
      expect(tester.getSize(nine).width, greaterThan(800), reason: 'scrolls');
    });

    testWidgets('a change under an earlier answer is said over the question '
        'field, and Show goes to it (obf-1418)', (tester) async {
      final milk = Notes(store).capture('Milk');
      final claude = FakeProvider()
        ..tool('read_note', {'id': milk.id})
        ..tool('edit_note', {'id': milk.id, 'text': 'Oat milk'});
      store.allowAsking(fakeClaude);
      final bots = AskBotStore(FakeSecrets())
        ..keep(AskBot(anthropic: fakeClaude).allowChanges(true));
      await pumpAsk(tester, claude, bots: bots, size: const Size(400, 800));
      await ask(tester, 'Make it oat milk');
      for (var i = 0; i < 12; i++) {
        await ask(tester, 'And now?');
      }
      expect(key('ask-changes-waiting').hitTestable(), findsOneWidget);
      expect(key('ask-accept-0').hitTestable(), findsNothing);
      await tester.tap(key('ask-changes-show'));
      await tester.pumpAndSettle();
      expect(key('ask-accept-0').hitTestable(), findsOneWidget);

      // Start over drops the chat, not the change.
      store.dropAskThread();
      await tester.pumpWidget(const SizedBox());
      await pumpAsk(tester, FakeProvider());
      expect(find.text('Other changes by Ask that wait'), findsOneWidget);
      await press(tester, 'ask-accept-other');
      expect(Notes(store).byId(milk.id)?.text, 'Oat milk');
      expect(key('ask-changes-waiting'), findsNothing);
    });

    testWidgets('on, a change that changes nothing leaves no review '
        'waiting', (tester) async {
      store.allowAsking(fakeClaude);
      final milk = Notes(store).capture('Milk');
      Notes(store).setImportance(milk.id, Importance.important);
      final bots = AskBotStore(FakeSecrets())
        ..keep(AskBot(anthropic: fakeClaude).allowChanges(true));
      final claude = FakeProvider()
        ..tool('read_note', {'id': milk.id})
        ..tool('set_importance', {'id': milk.id, 'importance': 'important'});
      await pumpAsk(tester, claude, bots: bots);
      await ask(tester, 'Make the milk important');
      expect(claude.sent.length, greaterThan(1), reason: 'the tool ran');
      expect(store.aiTask, isNull);
      expect(key('ask-changes-waiting'), findsNothing);
      expect(key('ask-changed-0'), findsNothing);
    });

    testWidgets('Reject keeps nothing, also once Ask may no longer change '
        'anything; a password shows covered', (tester) async {
      store.allowAsking(fakeClaude);
      final bank = Notes(store).capture('Bank\nuser: ada');
      store.forAi(
        () => store.askChange('make_login', {
          'id': bank.id,
          'password': 'kiwi-42',
        }),
      );
      final claude = FakeProvider();
      await pumpAsk(tester, claude);
      expect(key('ask-changes-waiting'), findsOneWidget);
      await press(tester, 'ask-inspect-other');
      expect(find.text('Logins changed'), findsOneWidget);
      expect(find.text('+ Password: ••••••'), findsOneWidget);
      expect(find.textContaining('kiwi-42'), findsNothing);
      await press(tester, 'ask-reject-other');
      expect(
        announcements.visible,
        'The changes by Ask were rejected; nothing was kept.',
      );
      expect(store.aiTask, isNull);
      expect(Logins(store).isLogin(bank.id), isFalse);
      expect(key('ask-changes-waiting'), findsNothing);
    });
  });

  group('the model (obf-1249, obf-1346)', () {
    const models = ['qwen2.5:3b', 'qwen3:4b', 'llama3.2:3b'];

    /// The model the badge over the question field shows.
    String badgeModel(WidgetTester tester) =>
        tester.widget<SettingBadge>(key('ask-model')).value!;

    Future<void> openModels(WidgetTester tester) async {
      await tester.tap(key('ask-model'));
      await tester.pumpAndSettle();
    }

    Future<void> closeModels(WidgetTester tester) async {
      await tester.tap(key('badge-close'));
      await tester.pumpAndSettle();
    }

    /// Types [name] into the list's "Other model…" and sends it.
    Future<void> typeModel(WidgetTester tester, String name) async {
      await tester.enterText(key('ask-model-other'), name);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    /// The bot [secrets] keep, as Settings reads it.
    Map<String, Object?> keptBot(FakeSecrets secrets) =>
        jsonDecode(secrets.kept['ask-bot']!) as Map<String, Object?>;

    AskBotStore botsIn(FakeSecrets secrets, [AskProvider? provider]) {
      final chosen = provider ?? fakeClaude;
      final bot = AskBot(protocol: chosen.protocol).withProvider(chosen);
      secrets.kept['ask-bot'] = jsonEncode(bot.toJson());
      return AskBotStore(secrets);
    }

    testWidgets('nothing is listed before Allow, nor with Ask off; once '
        'allowed, the model badge\'s list offers the models the provider '
        'lists, the one asked marked', (tester) async {
      store.askOn = true;
      final provider = FakeProvider(models: [...models, 'claude-opus-5-5']);
      await pumpAsk(tester, provider);
      expect(key('ask-consent'), findsOneWidget);
      expect(provider.listed, isEmpty, reason: 'nothing before Allow');
      await tester.tap(key('ask-allow'));
      await tester.pumpAndSettle();
      expect(provider.listed, hasLength(1));
      expect(provider.listed.single.url, anthropicModelsUrl);
      expect(provider.listed.single.header('x-api-key'), 'sk-test');
      expect(provider.sent, isEmpty, reason: 'no question asked');
      expect(badgeModel(tester), 'claude-opus-5-5');
      await openModels(tester);
      expect(find.byType(AlertDialog), findsOneWidget);
      for (final model in models) {
        expect(key('ask-model-row-$model'), findsOneWidget, reason: model);
        expect(
          find.byTooltip('Remove $model from the list'),
          findsOneWidget,
          reason: model,
        );
      }
      expect(
        find.descendant(
          of: key('ask-model-entry-claude-opus-5-5'),
          matching: key('ask-model-asked'),
        ),
        findsOneWidget,
      );
      expect(key('ask-model-asked'), findsOneWidget);
      expect(find.text('Other model…'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());

      // With Ask off nothing is listed, the provider allowed or not.
      store.askOn = false;
      final off = FakeProvider(models: models);
      await pumpAsk(tester, off);
      expect(key('ask-model'), findsOneWidget);
      expect(off.listed, isEmpty);
    });

    testWidgets('the x takes a model off the list on this phone, kept '
        'beside the provider; the model asked stays asked', (tester) async {
      store
        ..askOn = true
        ..allowAsking(fakeClaude);
      final secrets = FakeSecrets();
      final bots = botsIn(secrets);
      final provider = FakeProvider(models: [...models, 'claude-opus-5-5']);
      await pumpAsk(tester, provider, bots: bots);
      await openModels(tester);
      await tester.tap(key('ask-model-remove-qwen3:4b'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'stays open');
      expect(key('ask-model-row-qwen3:4b'), findsNothing);
      expect(key('ask-model-row-qwen2.5:3b'), findsOneWidget);
      expect(key('ask-model-row-llama3.2:3b'), findsOneWidget);
      expect(keptBot(secrets)['removedAnthropic'], ['qwen3:4b']);
      expect(keptBot(secrets)['removedOpenai'], isEmpty);

      await tester.tap(key('ask-model-remove-claude-opus-5-5'));
      await tester.pumpAndSettle();
      expect(keptBot(secrets)['removedAnthropic'], [
        'qwen3:4b',
        'claude-opus-5-5',
      ]);
      expect((await bots.read()).provider.model, 'claude-opus-5-5');
      expect(badgeModel(tester), 'claude-opus-5-5');
      await closeModels(tester);

      // Opened again, the list leaves them out.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await openModels(tester);
      expect(key('ask-model-row-qwen3:4b'), findsNothing);
      expect(key('ask-model-row-claude-opus-5-5'), findsNothing);
      expect(key('ask-model-row-llama3.2:3b'), findsOneWidget);
    });

    testWidgets('a model picked on the list is the provider\'s model from '
        'then on, asked about once and sent with the next question', (
      tester,
    ) async {
      store
        ..askOn = true
        ..allowAsking(fakeClaude);
      final secrets = FakeSecrets();
      final bots = botsIn(secrets);
      final provider = FakeProvider(models: models);
      await pumpAsk(tester, provider, bots: bots);
      await openModels(tester);
      await tester.tap(key('ask-model-row-llama3.2:3b'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing, reason: 'closed');
      expect(badgeModel(tester), 'llama3.2:3b');
      expect((await bots.read()).provider.model, 'llama3.2:3b');
      expect(
        keptBot(secrets)['anthropic'],
        containsPair('model', 'llama3.2:3b'),
      );
      expect(
        find.textContaining('to Anthropic, model llama3.2:3b'),
        findsOneWidget,
      );

      // Another model is another permission.
      await ask(tester, 'Where is my passport?');
      expect(provider.sent, isEmpty);
      expect(key('ask-consent'), findsOneWidget);
      expect(
        find.textContaining('to Anthropic, model llama3.2:3b'),
        findsOneWidget,
      );
      await tester.tap(key('ask-allow'));
      await tester.pumpAndSettle();
      await tester.tap(key('ask-button'));
      await tester.pumpAndSettle();
      expect(provider.questions, ['Where is my passport?']);
      expect(
        jsonDecode(provider.sent.single.body),
        containsPair('model', 'llama3.2:3b'),
      );

      // It stays for the page opened again.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(badgeModel(tester), 'llama3.2:3b');
    });

    testWidgets('a name typed into Other model… counts once sent: a model '
        'taken off the list comes back; an empty name picks nothing', (
      tester,
    ) async {
      store
        ..askOn = true
        ..allowAsking(fakeClaude);
      final secrets = FakeSecrets();
      final bots = botsIn(secrets);
      final provider = FakeProvider(models: models);
      await pumpAsk(tester, provider, bots: bots);
      await openModels(tester);
      await tester.tap(key('ask-model-remove-qwen3:4b'));
      await tester.pumpAndSettle();

      await tester.enterText(key('ask-model-other'), 'qwen3:4b');
      await tester.pump();
      expect(
        (await bots.read()).provider.model,
        'claude-opus-5-5',
        reason: 'not while typed',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing, reason: 'closed');
      expect((await bots.read()).provider.model, 'qwen3:4b');
      expect(badgeModel(tester), 'qwen3:4b');
      expect(keptBot(secrets)['removedAnthropic'], isEmpty);
      await openModels(tester);
      expect(key('ask-model-row-qwen3:4b'), findsOneWidget);

      await typeModel(tester, '  ');
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'stays open');
      await closeModels(tester);
      expect((await bots.read()).provider.model, 'qwen3:4b');
      expect(badgeModel(tester), 'qwen3:4b');
    });

    testWidgets('the model asked, taken off the list, comes back once its '
        'name is typed again', (tester) async {
      store
        ..askOn = true
        ..allowAsking(fakeClaude);
      final secrets = FakeSecrets();
      final bots = botsIn(secrets);
      final provider = FakeProvider(models: [...models, 'claude-opus-5-5']);
      await pumpAsk(tester, provider, bots: bots);
      await openModels(tester);
      await tester.tap(key('ask-model-remove-claude-opus-5-5'));
      await tester.pumpAndSettle();
      await closeModels(tester);
      expect(keptBot(secrets)['removedAnthropic'], ['claude-opus-5-5']);

      await openModels(tester);
      await typeModel(tester, 'claude-opus-5-5');
      expect(keptBot(secrets)['removedAnthropic'], isEmpty);
      expect((await bots.read()).provider.model, 'claude-opus-5-5');
    });

    testWidgets('nothing is listed for a provider that may not be listed, '
        'allowed or not', (tester) async {
      store
        ..askOn = true
        ..allowAsking(fakeClaude)
        ..allowAsking(AskProvider.entered(AskProtocol.anthropic));
      final provider = FakeProvider(models: models);
      await pumpAsk(
        tester,
        provider,
        bots: fakeBots(AskProvider.entered(AskProtocol.anthropic)),
      );
      expect(key('ask-model'), findsOneWidget);
      expect(provider.listed, isEmpty, reason: 'Anthropic without a key');
    });

    testWidgets('a screen reader hears each row as one, the one asked '
        'selected, picks it with a tap and removes it with its action; a '
        'long name fits a phone', (tester) async {
      final semantics = tester.ensureSemantics();
      store
        ..askOn = true
        ..allowAsking(fakeClaude);
      final secrets = FakeSecrets();
      final bots = botsIn(secrets);
      final long = 'a-very-long-model-name-from-a-provider-${'x' * 20}';
      final provider = FakeProvider(
        models: [...models, 'claude-opus-5-5', long],
      );
      await pumpAsk(tester, provider, bots: bots, size: const Size(411, 860));
      expect(find.bySemanticsLabel('Model: claude-opus-5-5'), findsOneWidget);
      await openModels(tester);
      expect(key('ask-model-row-$long'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        find.bySemanticsLabel('Remove qwen3:4b from the list'),
        findsNothing,
      );
      expect(
        tester.getSemantics(key('ask-model-row-claude-opus-5-5')),
        isSemantics(isSelected: true),
      );

      final remove = CustomSemanticsAction.getIdentifier(
        CustomSemanticsAction(label: 'Remove qwen3:4b from the list'),
      );
      final row = tester.getSemantics(key('ask-model-row-qwen3:4b'));
      expect(row.getSemanticsData().customSemanticsActionIds, contains(remove));
      row.owner!.performAction(row.id, SemanticsAction.customAction, remove);
      await tester.pumpAndSettle();
      expect(keptBot(secrets)['removedAnthropic'], ['qwen3:4b']);
      expect(key('ask-model-row-qwen3:4b'), findsNothing);
      expect((await bots.read()).provider.model, 'claude-opus-5-5');

      final llama = tester.getSemantics(key('ask-model-row-llama3.2:3b'));
      llama.owner!.performAction(llama.id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect((await bots.read()).provider.model, 'llama3.2:3b');
      semantics.dispose();
    });

    testWidgets('a provider that lists nothing leaves the name to be typed '
        'into Other model…', (tester) async {
      store
        ..askOn = true
        ..allowAsking(fakeClaude);
      final secrets = FakeSecrets();
      final bots = botsIn(secrets);
      for (final provider in [
        FakeProvider(),
        FakeProvider(models: models)..broken = noNetwork,
      ]) {
        await pumpAsk(tester, provider, bots: bots);
        expect(provider.listed, hasLength(1));
        await openModels(tester);
        expect(key('ask-model-none'), findsOneWidget);
        expect(
          find.text("No list from the provider. Type the model's name."),
          findsOneWidget,
        );
        expect(key('ask-model-row-qwen3:4b'), findsNothing);
        expect(key('ask-model-other'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
      await pumpAsk(tester, FakeProvider(), bots: bots);
      await openModels(tester);
      await typeModel(tester, 'qwen3:4b');
      expect(keptBot(secrets)['anthropic'], containsPair('model', 'qwen3:4b'));
    });

    testWidgets('the badges are still while a question is asked', (
      tester,
    ) async {
      store
        ..askOn = true
        ..allowAsking(fakeClaude);
      final hold = Completer<void>();
      final provider = FakeProvider(models: models)..holds[0] = hold;
      await pumpAsk(tester, provider);
      await tester.enterText(key('ask-question'), 'Where?');
      await tester.tap(key('ask-button'));
      await tester.pump();
      await tester.tap(key('ask-model'), warnIfMissed: false);
      await tester.tap(find.text('May change Notes'), warnIfMissed: false);
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        tester.widget<SegmentedButton<bool>>(key('ask-changes')).selected,
        {false},
      );
      hold.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('its ⚙ shows the model picked on the Ask page', (tester) async {
      store.askOn = true;
      final secrets = FakeSecrets();
      // An OpenAI-compatible provider with no model yet: the page is
      // open at once, and lists nothing before it is allowed.
      botsIn(secrets, AskProvider.entered(AskProtocol.openai));
      await startApp(tester, secrets: secrets);
      await showDashboard(tester);
      await tester.tap(key('ask'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No model is named'), findsOneWidget);
      expect(badgeModel(tester), 'None');
      await openModels(tester);
      await typeModel(tester, 'qwen3:4b');
      expect(find.textContaining('No model is named'), findsNothing);
      expect(badgeModel(tester), 'qwen3:4b');
      await tester.tap(key('ask-settings'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(key('ask-bot-model')).controller?.text,
        'qwen3:4b',
      );
    });
  });
}
