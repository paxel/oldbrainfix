import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:oldbrainfix_core/src/ask_guide.dart';
import 'package:oldbrainfix_core/src/guide_text.dart';
import 'package:test/test.dart';

import 'ask_test.dart'
    show Fake, anthropic, ask, calls, endTurn, lastSaid, openai, said, toolUse;
import 'ask_tools_test.dart' show ticking, utc;

/// What `read_guide` answers to [args] in [language], read as JSON.
Map<String, Object?> guide(
  Store store,
  Map<String, Object?> args, [
  String language = 'en',
  String tool = 'read_guide',
]) {
  final out = store.askTool(tool, args, utc, language: language);
  expect(out.isError, isFalse, reason: out.text);
  return jsonDecode(out.text) as Map<String, Object?>;
}

/// What `read_compendium` answers to [args] in [language], read as JSON.
Map<String, Object?> compendium(
  Store store,
  Map<String, Object?> args, [
  String language = 'en',
]) => guide(store, args, language, 'read_compendium');

/// Every box of the bundled guide in [language]: its page, its anchor,
/// its compendium section's name and that section's lines.
List<(String, String, String, List<String>)> bundledBoxes(String language) {
  final all = jsonDecode(guideJson) as Map<String, Object?>;
  return [
    for (final page
        in (all[language] as List<Object?>).cast<Map<String, Object?>>())
      for (final box in page['boxes'] as List<Object?>)
        if (box case {
          'box': final String anchor,
          'name': final String name,
          'deep': final List<Object?> deep,
        })
          (page['page'] as String, anchor, name, deep.cast<String>()),
  ];
}

void main() {
  late Store store;

  setUp(() => store = ticking());

  group('read_guide (obf-1223)', () {
    test('is offered as a tool that only reads, after the others', () {
      expect(askToolNames.reversed.take(2), ['read_compendium', 'read_guide']);
      final tool = askTools()[askToolNames.indexOf('read_guide')];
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
        expect(first.keys, ['page', 'title']);
        expect(first['page'], 'getting-started');
        expect(first['title'], 'Getting started');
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
          'Begin with an empty app. It offers the Starter Set, a list of '
          'ready-made Areas. Areas are groups for your Notes; you keep the '
          'ones you want. Simple shows the basics, Advanced adds the rest; '
          'you can change that later.\n'
          '## Set up this Device from another of yours',
        ),
      );
      expect(
        text,
        isNot(contains('1. Tap New to Old Brain Fix on the first screen.')),
      );
      final box = guide(store, {'page': 'getting-started', 'box': 'start-new'});
      expect(box.keys, ['box', 'page', 'text', 'title']);
      expect(box['title'], 'Getting started');
      final lines = (box['text'] as String).split('\n');
      expect(lines.take(3), [
        '## Start new (oldbrainfix://guide/getting-started#start-new)',
        'Begin with an empty app. It offers the Starter Set, a list of ready-made Areas. Areas are groups for your Notes; you keep the ones you want. Simple shows the basics, Advanced adds the rest; you can change that later.',
        'Phone:',
      ]);
      expect(lines, contains('Desktop:'));
      // The box's steps end it; its details are read_compendium's.
      expect(lines.last, matches(RegExp(r'^\d+\. ')));
      expect(lines, isNot(contains(startsWith('## Set up this Device'))));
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

  group('read_compendium (obf-1336)', () {
    const rest = 'Cut here; the rest is at ';
    const site = 'https://paxel.github.io/oldbrainfix';

    test('is offered after read_guide, with the page and the box it took', () {
      expect(askToolNames.last, 'read_compendium');
      final tool = askTools().last;
      expect(tool['name'], 'read_compendium');
      expect(tool['inputSchema'], containsPair('required', ['page', 'box']));
      expect(
        (tool['inputSchema'] as Map)['properties'],
        allOf(contains('page'), contains('box')),
      );
    });

    test("reads a box's section, cut with the address of the rest", () {
      for (final language in ['en', 'de']) {
        final boxes = bundledBoxes(language);
        expect(boxes, isNotEmpty);
        var cut = 0;
        for (final (page, anchor, name, deep) in boxes) {
          final out = compendium(store, {
            'page': page,
            'box': anchor,
          }, language);
          expect(out.keys, ['box', 'page', 'text', 'title'], reason: anchor);
          expect((out['box'], out['page']), (anchor, page));
          final url = '$site/$language/compendium/$page.html#$name';
          expect(out['text'], compendiumText(deep, url), reason: anchor);
          if (deep.join('\n').runes.length <= compendiumChars) {
            expect(out['text'], deep.join('\n'), reason: anchor);
            continue;
          }
          cut++;
          final lines = (out['text'] as String).split('\n');
          expect(lines.last, '$rest$url', reason: anchor);
          final kept = lines.take(lines.length - 1).join('\n');
          expect(kept.runes.length, lessThanOrEqualTo(compendiumChars));
          expect(deep.join('\n'), startsWith('$kept\n'), reason: anchor);
        }
        // Some sections are longer than a small model reads at once.
        expect(cut, greaterThan(0), reason: language);
      }
      final start = compendium(store, {
        'page': 'getting-started',
        'box': 'start-new',
      });
      expect(start['title'], 'Getting started');
      expect(
        start['text'],
        isNot(contains('(oldbrainfix://guide/getting-started#start-new)')),
      );
      final neu = compendium(store, {
        'page': 'getting-started',
        'box': 'neu-anfangen',
      }, 'de');
      expect(neu['title'], 'Erste Schritte');
      expect(neu['text'], isNot(start['text']));
    });

    test('reads the English compendium for another language, and by '
        'default', () {
      final (page, anchor, name, _) = bundledBoxes('en')
          .firstWhere((b) => b.$4.join('\n').runes.length > compendiumChars);
      final english = compendium(store, {'page': page, 'box': anchor});
      expect(
        english['text'],
        endsWith(
          '\n${rest}https://paxel.github.io/oldbrainfix/en/compendium/'
          '$page.html#$name',
        ),
      );
      for (final other in ['fr', 'EN', '']) {
        expect(
          compendium(store, {'page': page, 'box': anchor}, other),
          english,
          reason: other,
        );
      }
      expect(
        store.askTool('read_compendium', {
          'page': page,
          'box': anchor,
        }, utc).text,
        jsonEncode(english),
      );
    });

    test('an unknown page or box says which there are', () {
      final page = store.askTool('read_compendium', {
        'page': 'nope',
        'box': 'start-new',
      }, utc);
      expect(page.isError, isTrue);
      expect(page.text, startsWith('no guide page nope; the pages are '));
      expect(page.text, contains('getting-started, capture-and-sort'));
      final box = store.askTool('read_compendium', {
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
      // A box of the other language's guide is none here, nor its
      // section's name.
      for (final other in ['neu-anfangen', 'add-device']) {
        expect(
          store.askTool('read_compendium', {
            'page': 'getting-started',
            'box': other,
          }, utc).isError,
          isTrue,
          reason: other,
        );
      }
    });

    test('without a page or a box asks for both', () {
      for (final args in <Object?>[
        null,
        <String, Object?>{},
        {'page': 'getting-started'},
        {'box': 'start-new'},
        {'page': '', 'box': 'start-new'},
        {'page': 'getting-started', 'box': 7},
      ]) {
        final out = store.askTool('read_compendium', args, utc);
        expect(out.isError, isTrue, reason: '$args');
        expect(
          out.text,
          'name a page and one of its boxes, as read_guide takes them',
        );
      }
    });

    test('cuts a section at its last whole line, counted by code point', () {
      const url = 'https://x.test/a#b';
      expect(compendiumText(['ab', 'c'], url, 4), 'ab\nc');
      expect(compendiumText(['ab', 'cd', 'ef'], url, 5), 'ab\ncd\n$rest$url');
      expect(compendiumText(['ab', 'cd', 'ef'], url, 4), 'ab\n$rest$url');
      // A first line longer than the limit is cut inside.
      expect(compendiumText(['abcdef', 'g'], url, 3), 'abc\n$rest$url');
      // An emoji counts once, as in the desktop core.
      expect(compendiumText(['äö😀', 'x'], url, 4), 'äö😀\n$rest$url');
      expect(compendiumText(['äö😀üx'], url, 4), 'äö😀ü\n$rest$url');
      expect(compendiumText([], url), '');
      expect(compendiumChars, 4000);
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

    test('a model that read the compendium is told neither to search nor '
        'to read (obf-1336)', () async {
      Notes(store).capture('Help with the garden');
      final fake = Fake([
        calls('c1', 'find_notes', '{"words": ["help"]}'),
        calls(
          'c2',
          'read_compendium',
          '{"page": "getting-started", "box": "start-new"}',
        ),
        said(''),
        said('I explain the app.'),
      ]);
      expect(
        (await ask(store, fake, openai(), 'How can you help me?')).text,
        'I explain the app.',
      );
      expect(fake.bodies, hasLength(4));
      expect(lastSaid(fake, 3), answerAgain('How can you help me?'));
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
