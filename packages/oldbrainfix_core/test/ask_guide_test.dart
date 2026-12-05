import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_test.dart'
    show Fake, anthropic, ask, calls, endTurn, lastSaid, openai, said, toolUse;
import 'ask_tools_test.dart' show ticking, utc;

/// What `read_guide` answers to [args] in [language], read as JSON.
Map<String, Object?> guide(
  Store store,
  Map<String, Object?> args, [
  String language = 'en',
]) {
  final out = store.askTool('read_guide', args, utc, language: language);
  expect(out.isError, isFalse, reason: out.text);
  return jsonDecode(out.text) as Map<String, Object?>;
}

void main() {
  late Store store;

  setUp(() => store = ticking());

  group('read_guide (obf-1223)', () {
    test('is offered as a tool that only reads, after the others', () {
      expect(askToolNames.last, 'read_guide');
      final tool = askTools().last;
      expect(tool['name'], 'read_guide');
      expect(tool['inputSchema'], containsPair('required', <String>[]));
    });

    test('without a page lists the pages with their titles and '
        'summaries', () {
      for (final args in [
        <String, Object?>{},
        {'page': ''},
        {'page': 3},
      ]) {
        final pages = guide(store, args)['pages'] as List<Object?>;
        final first = pages.first as Map<String, Object?>;
        expect(first.keys, ['page', 'summary', 'title']);
        expect(first['page'], 'getting-started');
        expect(first['title'], 'Getting started');
        expect(first['summary'], isNotEmpty);
        expect([
          for (final p in pages) (p as Map<String, Object?>)['page'],
        ], containsAll(['desktop-app', 'calendar-apps']));
        expect(pages.any((p) => (p as Map)['page'] == 'index'), isFalse);
      }
    });

    test('with a page gives its outline, with a box the box in full', () {
      final outline = guide(store, {'page': 'getting-started'});
      expect(outline.keys, ['page', 'text', 'title']);
      final text = outline['text'] as String;
      expect(
        text,
        contains(
          '## Start new (oldbrainfix://guide/getting-started#start-new)\n'
          'Start with an empty app and the Areas you pick.\n'
          '## Add a Device of mine',
        ),
      );
      expect(text, isNot(contains('1. Tap New to Old Brain Fix.')));
      final box = guide(store, {'page': 'getting-started', 'box': 'start-new'});
      expect(box.keys, ['box', 'page', 'text', 'title']);
      expect(box['title'], 'Getting started');
      final lines = (box['text'] as String).split('\n');
      expect(lines.take(3), [
        '## Start new (oldbrainfix://guide/getting-started#start-new)',
        'Start with an empty app and the Areas you pick.',
        'Phone:',
      ]);
      expect(lines, containsAll(['Desktop:', 'More details:']));
      expect(lines, isNot(contains(startsWith('## Add a Device'))));
    });

    test('reads the guide in the language of the app, English for '
        'another', () {
      final de = guide(store, {'page': 'getting-started'}, 'de');
      expect(de['title'], 'Erste Schritte');
      expect(
        de['text'],
        contains('(oldbrainfix://guide/getting-started#neu-anfangen)'),
      );
      expect(
        guide(store, {
          'page': 'getting-started',
          'box': 'neu-anfangen',
        }, 'de')['text'],
        contains('Handy:'),
      );
      for (final other in ['fr', 'EN', '']) {
        expect(
          guide(store, {'page': 'getting-started'}, other),
          guide(store, {'page': 'getting-started'}),
          reason: other,
        );
      }
      // The default is English.
      expect(
        store.askTool('read_guide', <String, Object?>{}, utc).text,
        store
            .askTool('read_guide', <String, Object?>{}, utc, language: 'en')
            .text,
      );
    });

    test('an unknown page or box says which there are', () {
      final page = store.askTool('read_guide', {'page': 'nope'}, utc);
      expect(page.isError, isTrue);
      expect(page.text, startsWith('no guide page nope; the pages are '));
      expect(page.text, contains('getting-started, capture-and-sort'));
      final box = store.askTool('read_guide', {
        'page': 'calendar-apps',
        'box': 'start-new',
      }, utc);
      expect(box.isError, isTrue);
      expect(
        box.text,
        startsWith(
          'no box start-new on the guide page calendar-apps; its boxes are ',
        ),
      );
      // A box of the other language's guide is none here.
      expect(
        store.askTool('read_guide', {
          'page': 'getting-started',
          'box': 'neu-anfangen',
        }, utc).isError,
        isTrue,
      );
    });
  });

  group('the nudges (obf-1223)', () {
    test('Anthropic is told neither to search nor to read', () async {
      final notes = Notes(store);
      final note = notes.capture('Wifi password: kiwi-42');
      final quick = Fake([endTurn('I help you find what is in your Notes.')]);
      final helps = await ask(store, quick, anthropic, 'How can you help me?');
      expect(helps.text, 'I help you find what is in your Notes.');
      expect(quick.bodies, hasLength(1));
      final excerpt = Fake([
        toolUse('find_notes', {
          'words': ['wifi'],
        }),
        endTurn('kiwi-42.'),
      ]);
      expect((await ask(store, excerpt, anthropic, 'Wifi?')).read, isEmpty);
      expect(excerpt.bodies, hasLength(2));
      // An answer without words is sent back once, to answer only.
      final empty = Fake([endTurn(''), endTurn('Hello.')]);
      expect((await ask(store, empty, anthropic, 'Hi?')).text, 'Hello.');
      expect(lastSaid(empty, 1), answerAgain('Hi?'));
      expect(answerAgain('Hi?'), isNot(contains('Notes')));
      // Having read a Note, it answers from it.
      final read = Fake([
        toolUse('read_note', {'id': note.id}),
        endTurn(''),
        endTurn('kiwi-42.'),
      ]);
      expect((await ask(store, read, anthropic, 'Wifi?')).text, 'kiwi-42.');
      expect(lastSaid(read, 2), answerNow('Wifi?'));
      expect(note.id, isNotEmpty);
    });

    test('an OpenAI-compatible model is told to search and to read', () async {
      final note = Notes(store).capture('Wifi password: kiwi-42');
      final fake = Fake([
        said('I can help.'),
        calls('c1', 'find_notes', '{"words": ["wifi"]}'),
        said('kiwi'),
        calls('c2', 'read_note', jsonEncode({'id': note.id})),
        said('kiwi-42.'),
      ]);
      expect((await ask(store, fake, openai(), 'Wifi?')).text, 'kiwi-42.');
      expect(fake.bodies, hasLength(5));
      expect(lastSaid(fake, 1), searchFirst('Wifi?'));
      expect(lastSaid(fake, 3), readFirst([note.id]));
    });

    test('a model that read the guide is told neither to search nor to '
        'read', () async {
      Notes(store).capture('Help with the garden');
      final fake = Fake([
        calls('c1', 'find_notes', '{"words": ["help"]}'),
        calls('c2', 'read_guide', '{}'),
        said('I find your Notes and explain the app.'),
      ]);
      final asked = await ask(store, fake, openai(), 'How can you help me?');
      expect(asked.text, 'I find your Notes and explain the app.');
      expect(fake.bodies, hasLength(3));
      final empty = Fake([
        calls('c1', 'find_notes', '{"words": ["help"]}'),
        calls('c2', 'read_guide', '{"page": "nope"}'),
        said(''),
        said('I explain the app.'),
      ]);
      expect(
        (await ask(store, empty, openai(), 'How can you help me?')).text,
        'I explain the app.',
      );
      expect(lastSaid(empty, 3), answerAgain('How can you help me?'));
    });
  });

  test('Ask reads the guide in the language of its conversation', () async {
    final fake = Fake([
      toolUse('read_guide', {'page': 'getting-started'}),
      endTurn('Fertig.'),
    ]);
    await store.ask(
      AskConversation(
        anthropic,
        const [],
        'Wie fange ich an?',
        'now',
        language: 'de',
      ),
      fake,
      utc,
    );
    final result =
        ((lastSaid(fake, 1) as List<Object?>).single
                as Map<String, Object?>)['content']
            as String;
    expect(result, contains('Erste Schritte'));
  });
}
