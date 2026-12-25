import 'dart:math';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'alarms_test.dart' show europe;
import 'remove_media_test.dart' show extracted;

/// Stand-ins for photos and recordings: a JPEG start, so the store keeps
/// the photo as it is, then [n].
Uint8List photo(int n) => Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9, n]);
Uint8List voice(int n) => Uint8List.fromList([0x52, 0x49, 0x46, 0x46, n]);

/// A photo's hash, as an image in a formatted text names it.
final _hash = '0123456789abcdef' * 4;

/// Formatted texts that show no words, one per way a text can hide all
/// of them (obf-1395): an empty code block, one with a language, a link
/// without a label, an image without an alt text, a bracketed and a
/// doodle's span without words, a highlight of its colour around a byte
/// order mark, a numbered item without words, an empty table marked to
/// head its first column, a table's cell beyond its header's, an
/// Extracted text header with nothing under it.
final _showingNoWords = [
  '```\n```',
  '```js\n```',
  '[](https://example.org)',
  '![](photo:$_hash)',
  '[]{.red}',
  '[]{.ring}',
  '==\ufeff=={.green}',
  '1.',
  '${MarkdownTables.headingColumnLine}\n| |\n|-|',
  '| |\n|-|\n| | Laps',
  '${ExtractedText.header}\n',
];

/// Every day from 25 October 2026 at 10:00, as a Session's Routine runs.
final _daily = Schedule(
  start: Day(2026, 10, 25),
  times: [ClockTime(10, 0)],
  rule: Recurrence(frequency: Frequency.daily),
);

void main() {
  late Store store;
  late Notes notes;

  setUp(() {
    // 09:00 on Saturday, 24 October 2026, in Europe.
    store = Store.inMemory(clock: () => DateTime.utc(2026, 10, 24, 7));
    notes = Notes(store);
  });
  tearDown(() => store.close());

  Wordless? wordless(String id) => notes.byId(id)?.wordless;

  group('a Note without words is titled', () {
    test('as a voice recording when it holds only recordings', () {
      final untranscribed = notes.capture('', recordings: [voice(1)]);
      final silent = notes.capture('', recordings: [voice(2)]);
      notes.setTranscript(silent.id, silent.recordings.single, '');
      expect(wordless(untranscribed.id), Wordless.voiceRecording);
      expect(wordless(silent.id), Wordless.voiceRecording);
    });

    test('as a photo when it holds a photo, recordings or not', () {
      final receipt = notes.capture('', photos: [photo(1)]);
      final both = notes.capture(
        '',
        photos: [photo(2)],
        recordings: [voice(1)],
      );
      expect(wordless(receipt.id), Wordless.photo);
      expect(wordless(both.id), Wordless.photo);
    });

    test('as a Plain Note when it holds nothing (obf-1395)', () {
      final empty = notes.capture('').id;
      final blank = notes.capture(' \n ').id;
      expect(wordless(empty), Wordless.plain);
      expect(wordless(blank), Wordless.plain);
      expect(notes.byId(empty)?.wordlessName, '');
      expect(Wordless.plain.name, 'plain');
    });

    test('as a photo when it holds only a photo, or held one whose text '
        'stayed (obf-1395)', () {
      final receipt = notes.capture('', photos: [photo(1)]);
      expect(wordless(receipt.id), Wordless.photo);
      // As versions before obf-1084 removed a photo: its Photo Text stayed
      // beside the Note, and no words went into its text.
      final shot = receipt.photos.single;
      store.append(receipt.id, NoteKeys.ocr(shot), 'RECEIPT');
      store.append(receipt.id, NoteKeys.photo(shot), null);
      final removed = notes.byId(receipt.id);
      expect(removed?.photos, isEmpty);
      expect(removed?.removedPhotos, [shot]);
      expect(removed?.shownName, '');
      expect(wordless(receipt.id), Wordless.photo);
    });

    test('by what it held when the file went and its text stayed', () {
      // As versions before obf-1084 removed a file: its text stayed
      // beside the Note.
      final memo = notes.capture('', recordings: [voice(1)]);
      final heard = memo.recordings.single;
      store.append(memo.id, NoteKeys.transcript(heard), 'call the bank');
      store.append(memo.id, NoteKeys.audio(heard), null);
      final both = notes.capture(
        '',
        photos: [photo(1)],
        recordings: [voice(2)],
      );
      store.append(both.id, NoteKeys.ocr(both.photos.single), 'RECEIPT');
      store.append(both.id, NoteKeys.photo(both.photos.single), null);
      expect(notes.byId(memo.id)?.recordings, isEmpty);
      expect(wordless(memo.id), Wordless.voiceRecording);
      expect(notes.byId(both.id)?.photos, isEmpty);
      expect(wordless(both.id), Wordless.photo);
    });

    test('as a file by its name when it holds files and no photo or '
        'recording, removed ones included', () {
      NewFile file(String name, int n) =>
          NewFile(name: name, bytes: Uint8List.fromList([n]));
      final lease = notes.capture(
        '',
        files: [file('Lease 2026.pdf', 1), file('Plan.zip', 2)],
      );
      final nameless = notes.capture('', files: [file('', 3)]);
      final withPhoto = notes.capture(
        '',
        photos: [photo(1)],
        files: [file('a.pdf', 4)],
      );
      final withVoice = notes.capture(
        '',
        recordings: [voice(1)],
        files: [file('b.pdf', 5)],
      );
      expect(wordless(lease.id), Wordless.file);
      expect(notes.byId(lease.id)?.wordlessName, 'Lease 2026.pdf');
      expect(wordless(nameless.id), Wordless.file);
      expect(notes.byId(nameless.id)?.wordlessName, '');
      expect(wordless(withPhoto.id), Wordless.photo);
      expect(notes.byId(withPhoto.id)?.wordlessName, '');
      expect(wordless(withVoice.id), Wordless.voiceRecording);
      expect(notes.byId(withVoice.id)?.wordlessName, '');
      // The file went, its text a version before kept beside it stayed:
      // still titled by it.
      final rent = notes.capture('', files: [file('Rent.txt', 6)]);
      final hash = notes.byId(rent.id)!.attachments.single.hash;
      store.append(rent.id, NoteKeys.fileText(hash), '500 EUR');
      notes.removeAttachment(rent.id, hash);
      expect(notes.byId(rent.id)?.attachments, isEmpty);
      expect(wordless(rent.id), Wordless.file);
      expect(notes.byId(rent.id)?.wordlessName, 'Rent.txt');
      expect(wordless(notes.capture('Words').id), Wordless.plain);
    });

    test('as the list it is when a list has no Name (#309), by what it '
        'holds first', () {
      final socks = notes.capture('Socks\nTent').id;
      Checklists(store).makeFromText(socks);
      expect(wordless(socks), Wordless.checklist);
      final milk = notes.capture('Milk').id;
      ShoppingLists(store).makeFromText(milk);
      expect(wordless(milk), Wordless.shoppingList);
      // What it holds wins.
      final receipt = notes.capture('Bread', photos: [photo(1)]).id;
      ShoppingLists(store).makeFromText(receipt);
      expect(wordless(receipt), Wordless.photo);
      // Back to a plain Note, and a kind no app writes, a Plain Note
      // (obf-1395).
      Checklists(store).toPlain(socks);
      expect(wordless(socks), Wordless.plain);
      store.append(milk, ChecklistKeys.kind, 'tally:x');
      expect(wordless(milk), Wordless.plain);
    });

    test('as its kind when a Login, a Person or an Account has no words '
        '(obf-1384), by what it holds first', () {
      final bank = notes.capture('').id;
      Logins(store).make(bank);
      expect(wordless(bank), Wordless.login);
      final anna = notes.capture('').id;
      PersonNotes(store).make(anna);
      expect(wordless(anna), Wordless.person);
      final giro = notes.capture('').id;
      AccountNotes(store).make(giro, 'EUR');
      expect(wordless(giro), Wordless.account);
      // What it holds wins.
      final receipt = notes.capture('', photos: [photo(1)]).id;
      AccountNotes(store).make(receipt, 'EUR');
      expect(wordless(receipt), Wordless.photo);
    });

    test('as its kind when a Tally or a Session has no words (obf-1389), '
        'by what it holds first', () {
      final pushUps = notes.capture('').id;
      Tallies(store).addField(pushUps, name: 'Times');
      expect(wordless(pushUps), Wordless.tally);
      final sport = notes.capture('').id;
      final sessions = Sessions(store);
      sessions.spawn(
        sport,
        _daily,
        pool: [pushUps],
        count: 1,
        rule: SessionRule.rolling,
      );
      expect(wordless(sport), Wordless.session);
      // A Plain Note again (obf-1395).
      sessions.unmake(sport);
      expect(wordless(sport), Wordless.plain);
      // What it holds wins.
      final chart = notes.capture('', photos: [photo(6)]).id;
      Tallies(store).addField(chart, name: 'Times');
      expect(wordless(chart), Wordless.photo);
    });

    test('as a Tally or a Session where what makes it one lies elsewhere, '
        'as older versions wrote it (obf-1389)', () {
      final kinds = NoteKinds(store);
      // A Tally merged into a Note without words, as a version before
      // obf-1236 merged any Kinds.
      final host = notes.capture('').id;
      final laps = notes.capture('Laps').id;
      Tallies(store).addField(laps, name: 'Laps');
      store.append(laps, NoteKeys.merged, host);
      expect(kinds.of(host), NoteKind.tally);
      expect(wordless(host), Wordless.tally);
      // The Merge undone, a Plain Note (obf-1395).
      store.append(laps, NoteKeys.merged, null);
      expect(kinds.of(host), NoteKind.plain);
      expect(wordless(host), Wordless.plain);
      // A Session whose setup an older version left on its Routine.
      final pushUps = notes.capture('Push-ups').id;
      Tallies(store).addField(pushUps, name: 'Times');
      final sport = notes.capture('').id;
      Routines(store).spawn(
        sport,
        _daily,
        within: (id) {
          store.append(id, SessionKeys.pool, pushUps);
          store.append(id, SessionKeys.count, '1');
          store.append(id, SessionKeys.rule, 'rolling');
        },
      );
      expect(kinds.of(sport), NoteKind.session);
      expect(wordless(sport), Wordless.session);
      // Made a plain Note again, its Routine a plain one.
      Sessions(store).unmake(sport);
      expect(kinds.of(sport), NoteKind.plain);
      expect(wordless(sport), Wordless.plain);
    });

    test('as a Tally or a Session where what makes it one lies elsewhere '
        'whatever its text, while it shows no words (obf-1395)', () {
      String capture(String text) =>
          notes.capture(text, format: TextFormats.markdown).id;
      void mergeTally(String into) {
        final tally = notes.capture('Laps').id;
        Tallies(store).addField(tally, name: 'Laps');
        store.append(tally, NoteKeys.merged, into);
      }

      final pushUps = notes.capture('Push-ups').id;
      Tallies(store).addField(pushUps, name: 'Times');
      void leaveSession(String note) {
        Routines(store).spawn(
          note,
          _daily,
          within: (id) {
            store.append(id, SessionKeys.pool, pushUps);
            store.append(id, SessionKeys.count, '1');
            store.append(id, SessionKeys.rule, 'rolling');
          },
        );
      }

      for (final text in _showingNoWords) {
        final host = capture(text);
        expect(notes.byId(host)?.shownName, '', reason: text);
        mergeTally(host);
        expect(wordless(host), Wordless.tally, reason: text);
        final sport = capture(text);
        leaveSession(sport);
        expect(NoteKinds(store).of(sport), NoteKind.session, reason: text);
        expect(notes.byId(sport)?.shownName, '', reason: text);
        expect(wordless(sport), Wordless.session, reason: text);
      }
      // One with words goes by them; what it would be titled without them
      // is never read.
      final named = capture('Lap log');
      mergeTally(named);
      expect(NoteKinds(store).of(named), NoteKind.tally);
      expect(notes.byId(named)?.shownName, 'Lap log');
      // So does one whose words its text alone cannot tell (obf-1395).
      for (final (text, name) in [
        ('[Lap log](https://example.org)', 'Lap log'),
        ('```js\n```\nLap log', 'Lap log'),
        ('| Lap | log |\n|-|-|', 'Lap log'),
      ]) {
        final host = capture(text);
        mergeTally(host);
        expect(NoteKinds(store).of(host), NoteKind.tally, reason: text);
        expect(notes.byId(host)?.shownName.trim(), name, reason: text);
      }
    });

    test('by its words when its text alone tells it shows some, never '
        'when it shows none (obf-1395)', () {
      const h = ExtractedText.header;
      const line = MarkdownTables.headingColumnLine;
      // The samples the tests of the formatted text and of the text read
      // out use, the ways to hide words and mixes of them with words.
      final samples = [
        '# Héading\r\n- **milk** 🧠\n\t* x\\y',
        '# Shop\r\n- **milk**\n\n> `x` [y](z)',
        '<b>bold</b>',
        '&amp;',
        '-x',
        '1.x',
        '1234567890. ten digits',
        '---',
        '    > four spaces',
        '[no link] (u)',
        '[a](u "title")',
        '[a [b](c)](d)',
        '**not bold** *nor* ~~this~~ `or` [this](u) ![or](this)',
        r'C:\path\*x \\ end\',
        '#tag snake_case my_tag _x_ a~b ~~',
        '| a | b |\n|---|:-:|\n| c | d |',
        '- | -\n|-|\nx',
        '$line\na|b\n-|-',
        '$line\nx',
        'a | b\n-|-',
        '# T\r\n$line\r\n| a | *b* |\r\n|---|---|\r\n|  | c |',
        'a\nb\n| c | d |\n|---|---|\n# e',
        '```',
        '```\n```',
        '~~~ x\n~~~',
        '```sh\necho hi\n```',
        '☐ milk\n✅ eggs',
        '- ☐ milk',
        '||secret||',
        'a ||b|| c',
        '==x=={.green}',
        '==x==',
        '[text]{.red .large}',
        '[word]{.ring}',
        '[a]{.from-1} [b]{.to-1}',
        '#a `#b` [#c](https://x.org/#d) #e\n# Heading #f',
        '$h\nRECEIPT\nTotal',
        '\n \n$h\n\n  \nRECEIPT\n\nTotal',
        ' -----8<-------- \r\n# Extracted text \r\nA',
        '$h\n$h\nA\n$h\nB',
        '$h\n \n',
        h,
        '-----8<--------\nA',
        'Shed\n\n$h\nA',
        '  \nShed',
        '',
        ' \n\t',
        '#',
        '# ',
        '> ',
        '- ',
        '12. ',
        '`` ``',
        '**',
        '\u00a0',
        '\ufeff',
        '\u2003x',
        '\u200b',
        '![x](photo:$_hash)',
        '[](https://example.org) Lap',
        '[]{.red} x',
        '1. one',
        '$h\nLap',
        '| a |\n|-|\n| | x',
        ..._showingNoWords,
      ];
      for (final format in [TextFormats.markdown, TextFormats.plain]) {
        for (final text in samples) {
          final note = notes.capture(text, format: format);
          if (!certainlyShowsWords(note.textFormat, note.text)) continue;
          expect(
            notes.byId(note.id)?.shownName,
            isNotEmpty,
            reason: '$format: $text',
          );
        }
      }
      // And mixes of the marks, as a Note's name would be worked out.
      const alphabet = [
        ' ', '\n', '\r\n', '\t', '|', '-', ':', '[', ']', '(', ')', //
        '{', '}', '.', '=', '==', '1', '1.', 'a', 'é', '`', '```', '~',
        '~~~', '<!--', line, ExtractedText.scissors, '# Extracted text',
        '☐', '\u00a0', '!', r'\', '.red', '.ring', '#', '>', '*', '_',
        '+', '||', 'https://x.org',
      ];
      final random = Random(1395);
      for (var n = 0; n < 5000; n++) {
        final text = [
          for (var i = random.nextInt(12); i > 0; i--)
            alphabet[random.nextInt(alphabet.length)],
        ].join();
        for (final format in [TextFormats.markdown, TextFormats.plain]) {
          if (!certainlyShowsWords(format, text)) continue;
          final shown = TextFormats.screen(
            format,
            ExtractedText.unheaded(TextBoxes.strip(text)),
          );
          expect(shown.trim(), isNotEmpty, reason: '$format: $text');
        }
      }
      // A text with words and none of the marks is told by itself.
      expect(certainlyShowsWords(TextFormats.markdown, '# Lap log'), isTrue);
      expect(certainlyShowsWords(TextFormats.plain, '[](x)'), isTrue);
      expect(certainlyShowsWords(TextFormats.markdown, '[](x)'), isFalse);
      expect(certainlyShowsWords(TextFormats.plain, ' \n'), isFalse);
    });

    test('as its kind for every kind of Note, a plain one as a Plain Note '
        '(obf-1389, obf-1395)', () {
      final picked = notes.capture('Push-ups').id;
      Tallies(store).addField(picked, name: 'Times');
      for (final kind in NoteKind.values) {
        final id = notes.capture('').id;
        // A kind added to NoteKind breaks this switch until the walk
        // makes one of it too.
        switch (kind) {
          case NoteKind.plain:
            break;
          case NoteKind.checklist:
            Checklists(store).make(id);
          case NoteKind.shoppingList:
            ShoppingLists(store).make(id);
          case NoteKind.tally:
            Tallies(store).addField(id, name: 'Times');
          case NoteKind.session:
            Sessions(store).spawn(
              id,
              _daily,
              pool: [picked],
              count: 1,
              rule: SessionRule.rolling,
            );
          case NoteKind.login:
            Logins(store).make(id);
          case NoteKind.person:
            PersonNotes(store).make(id);
          case NoteKind.account:
            AccountNotes(store).make(id, 'EUR');
        }
        expect(NoteKinds(store).of(id), kind);
        if (kind == NoteKind.plain) {
          expect(wordless(id), Wordless.plain);
        } else {
          expect(
            wordless(id),
            isNot(anyOf(isNull, Wordless.photo, Wordless.plain)),
            reason: '$kind',
          );
        }
      }
    });

    test('in its alarms as in its rows', () {
      final routines = Routines(store);
      final memo = notes.capture('', recordings: [voice(1)]);
      final receipt = notes.capture('', photos: [photo(1)]);
      final lease = notes.capture(
        '',
        files: [
          NewFile(name: 'Lease.pdf', bytes: Uint8List.fromList([1])),
        ],
      );
      final empty = notes.capture('');
      for (final note in [memo, receipt, lease, empty]) {
        routines.spawn(
          note.id,
          Schedule(start: Day(2026, 10, 25), times: [ClockTime(10, 0)]),
        );
      }
      final titled = {
        for (final alarm in Alarms(store).plan(europe))
          routines.byId(alarm.routineId)?.noteId: (
            alarm.wordless,
            alarm.wordlessName,
          ),
      };
      expect(titled, {
        memo.id: (Wordless.voiceRecording, ''),
        receipt.id: (Wordless.photo, ''),
        lease.id: (Wordless.file, 'Lease.pdf'),
        empty.id: (Wordless.plain, ''),
      });
    });
  });

  group('a Note without typed text is named by the text read out of its '
      'files (obf-1234)', () {
    String? name(String id) => notes.byId(id)?.shownName;
    String? calendar(String id) => notes.byId(id)?.calendarText;

    test('as its own text, from the first line with words after the '
        'block\'s header, for the calendar too', () {
      final memo = notes.capture('', recordings: [voice(1)]);
      notes.setTranscript(
        memo.id,
        memo.recordings.single,
        '\n  Call the plumber  \nabout the leak\n',
      );
      final read = extracted('Call the plumber  \nabout the leak');
      expect(notes.byId(memo.id)?.text, read);
      expect(name(memo.id), 'Call the plumber  \nabout the leak');
      expect(calendar(memo.id), 'Call the plumber  \nabout the leak');
    });

    test('not by a Transcript a version before kept beside it', () {
      final memo = notes.capture('', recordings: [voice(1)]);
      store.append(
        memo.id,
        NoteKeys.transcript(memo.recordings.single),
        'Call the plumber',
      );
      expect(name(memo.id), '');
      expect(calendar(memo.id), '');
      expect(notes.byId(memo.id)?.wordless, Wordless.voiceRecording);
    });

    test('by its own text first while it has any', () {
      final groceries = notes.capture('Groceries', recordings: [voice(1)]);
      notes.setTranscript(groceries.id, groceries.recordings.single, 'Milk');
      final text = 'Groceries\n\n${extracted('Milk')}';
      expect(name(groceries.id), text);
      expect(calendar(groceries.id), text);
    });

    test('by nothing while nothing was read out of it, titled by what it '
        'holds', () {
      final untranscribed = notes.capture('', recordings: [voice(1)]);
      final silent = notes.capture('', recordings: [voice(2)]);
      notes.setTranscript(silent.id, silent.recordings.single, '  ');
      for (final note in [untranscribed, silent]) {
        expect(name(note.id), '');
        expect(calendar(note.id), '');
        expect(notes.byId(note.id)?.wordless, Wordless.voiceRecording);
      }
    });

    test('in its alarms and Heads-ups', () {
      final routines = Routines(store);
      final memo = notes.capture('', recordings: [voice(1)]);
      notes.setTranscript(memo.id, memo.recordings.single, 'Pills\nblue');
      final silent = notes.capture('', recordings: [voice(2)]);
      for (final note in [memo, silent]) {
        final id = routines
            .spawn(
              note.id,
              Schedule(start: Day(2026, 10, 25), times: [ClockTime(10, 0)]),
            )
            .id;
        routines.setHeadsUps(id, [20]);
      }
      String? noteOf(String routineId) => routines.byId(routineId)?.noteId;
      final alarms = Alarms(store);
      expect(
        {for (final a in alarms.plan(europe)) noteOf(a.routineId): a.text},
        {memo.id: 'Pills\nblue', silent.id: ''},
      );
      expect(
        {for (final h in alarms.headsUps(europe)) noteOf(h.routineId): h.text},
        {memo.id: 'Pills\nblue', silent.id: ''},
      );
    });

    test('in the calendar, its title the first line with words after the '
        'header, the text from there its description', () {
      final memo = notes.capture('', recordings: [voice(1)]);
      notes.setTranscript(memo.id, memo.recordings.single, 'Pills\nthe blue');
      final routine = Routines(store).spawn(
        memo.id,
        Schedule(start: Day(2026, 10, 25), times: [ClockTime(10, 0)]),
      );
      final text = notes.byId(memo.id)?.calendarText ?? '';
      final event = routineEvents(routine, text).single;
      expect(event.summary, 'Pills');
      expect(event.description, 'Pills\nthe blue');
    });
  });
}
