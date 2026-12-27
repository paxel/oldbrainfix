import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

final _at = DateTime.utc(2026, 10, 30, 9);
final _context = CaptureContext(captured: _at);

Note _note(
  String text, {
  String format = TextFormats.plain,
  List<String> photos = const [],
  List<String> recordings = const [],
  Map<String, String> transcripts = const {},
  Map<String, String> photoTexts = const {},
  List<String> removedRecordings = const [],
}) => Note(
  id: 'note:1',
  text: text,
  textFormat: format,
  context: _context,
  photos: photos,
  recordings: recordings,
  transcripts: transcripts,
  photoTexts: photoTexts,
  removedRecordings: removedRecordings,
);

Section _section(
  String text, {
  String format = TextFormats.plain,
  int day = 31,
  List<String> photos = const [],
  List<String> recordings = const [],
  Map<String, String> transcripts = const {},
}) => Section(
  id: 'section:$day',
  noteId: 'note:1',
  text: text,
  textFormat: format,
  context: CaptureContext(captured: DateTime.utc(2026, 10, day, 8)),
  photos: photos,
  recordings: recordings,
  transcripts: transcripts,
);

NoteShare _share(Note note, [List<Section> sections = const []]) =>
    NoteShare.of(note, sections, date: (d) => '${d.day}.${d.month}.');

void main() {
  test('the text and each Section under its date, plain without HTML', () {
    final share = _share(_note('Milk\n'), [
      _section('Eggs', day: 31),
      _section('', day: 1),
      _section('Bread', day: 2),
    ]);
    expect(share.text, 'Milk\n\n31.10.\nEggs\n\n2.10.\nBread');
    expect(share.html, isNull);
  });

  test('a formatted text goes as written, with HTML of the whole beside it', () {
    final share = _share(
      _note('**Milk** *now*', format: TextFormats.markdown),
      [_section('2*3*4 # x', day: 31)],
    );
    expect(share.text, '**Milk** *now*\n\n31.10.\n2*3*4 # x');
    expect(
      share.html,
      '<p><strong>Milk</strong> <em>now</em></p>\n<p>31.10.<br>2*3*4 # x</p>\n',
    );
  });

  test('boxes go as task list items, in HTML as their glyphs (#263)', () {
    final share = _share(
      _note('- ☐ milk\n- ✅ bread\n- ❌ eggs', format: TextFormats.markdown),
      [_section('- ☐ plain', day: 31)],
    );
    expect(
      share.text,
      '- [ ] milk\n- [x] bread\n- [x] ~~eggs~~\n\n31.10.\n- ☐ plain',
    );
    expect(
      share.html,
      '<ul><li>☐ milk</li><li>✅ bread</li><li>❌ eggs</li></ul>\n'
      '<p>31.10.<br>- ☐ plain</p>\n',
    );
  });

  test('Transcripts and Photo Texts go along only without words', () {
    final media = _note(
      '',
      photos: ['p1'],
      recordings: ['r1'],
      removedRecordings: ['r2'],
      photoTexts: {'p1': 'Sign: *open*'},
      transcripts: {'r1': 'buy milk', 'r2': 'and eggs '},
    );
    final share = _share(media, [
      _section('Seen', day: 31, recordings: ['r3'], transcripts: {'r3': 'x'}),
      _section('', day: 1, recordings: ['r4'], transcripts: {'r4': ''}),
    ]);
    expect(share.text, 'Sign: *open*\nbuy milk\nand eggs\n\n31.10.\nSeen');
    expect(share.html, isNull);
    expect(share.photos, ['p1']);
    expect(share.recordings, ['r1', 'r3', 'r4']);
    final worded = _share(
      _note('Shop', recordings: ['r1'], transcripts: {'r1': 'buy milk'}),
    );
    expect(worded.text, 'Shop');
    expect(worded.recordings, ['r1']);
  });

  test(
    'a Transcript beside a formatted Section reads as itself in the HTML',
    () {
      final share = _share(
        _note('', recordings: ['r1'], transcripts: {'r1': '*not bold*'}),
        [
          _section('- a', format: TextFormats.markdown, photos: ['p1', 'p1']),
        ],
      );
      expect(share.text, '*not bold*\n\n31.10.\n- a');
      expect(
        share.html,
        '<p>*not bold*</p>\n<p>31.10.</p>\n<ul><li>a</li></ul>\n',
      );
      expect(share.photos, ['p1']);
    },
  );

  group('the attached files go along (obf-1402)', () {
    late Store store;
    late Notes notes;
    setUp(() {
      store = Store.inMemory();
      notes = Notes(store);
    });
    tearDown(() => store.close());

    NewFile file(String name, String bytes) =>
        NewFile(name: name, bytes: Uint8List.fromList(bytes.codeUnits));
    NoteShare shareOf(String id) => _share(notes.byId(id)!, notes.sections(id));

    test("the Note's and then its Section's, in order", () {
      final note = notes.capture(
        'Lease',
        files: [file('Lease.pdf', 'lease'), file('Bill.txt', 'bill')],
      );
      final other = notes.capture('Plan', files: [file('Plan.ods', 'plan')]);
      notes
        ..merge(other.id, note.id)
        ..amend(note.id, 'Signed');
      expect(notes.sections(note.id), hasLength(2));
      final share = shareOf(note.id);
      expect(
        [for (final a in share.attachments) (a.hash, a.name, a.mediaType)],
        [
          (note.attachments[0].hash, 'Lease.pdf', 'application/pdf'),
          (note.attachments[1].hash, 'Bill.txt', 'text/plain'),
          (
            other.attachments.single.hash,
            'Plan.ods',
            'application/vnd.oasis.opendocument.spreadsheet',
          ),
        ],
      );
    });

    test("the same file once, named as the Note's own", () {
      final note = notes.capture('Lease', files: [file('Lease.pdf', 'lease')]);
      final other = notes.capture(
        'Again',
        files: [file('Copy.pdf', 'lease'), file('Plan.ods', 'plan')],
      );
      notes.merge(other.id, note.id);
      expect(
        [for (final a in shareOf(note.id).attachments) a.name],
        ['Lease.pdf', 'Plan.ods'],
      );
    });

    test('none of a Note without files', () {
      expect(shareOf(notes.capture('Milk').id).attachments, isEmpty);
    });

    test('of a Note that holds only a file', () {
      final note = notes.capture('', files: [file('Plan.ods', 'plan')]);
      final share = shareOf(note.id);
      expect(share.text, isEmpty);
      expect(share.attachments, note.attachments);
      expect(share.attachments, hasLength(1));
    });
  });

  group('a Checklist or Shopping List copies its Lines (#323)', () {
    late Store store;
    DateTime wall(DateTime utc) => utc;
    setUp(() => store = Store.inMemory());
    tearDown(() => store.close());

    test('a Checklist as a task list, a group indented', () {
      final note = Notes(store)
          .capture('Groceries\nMilk\n ✓ Eggs\n Butter\nBread *fresh*');
      Checklists(store).make(note.id);
      final lines = NoteShare.taskLines(store, note.id, wall);
      expect(
        NoteShare.taskList(lines!),
        '- [ ] Milk\n  - [x] Eggs\n  - [ ] Butter\n- [ ] Bread *fresh*',
      );
    });

    test('a Shopping List its struck Lines checked after the open ones, '
        'those gone left out', () {
      final note = Notes(store).capture('Shop\nMilk\nEggs\nTea\nCake');
      final lists = ShoppingLists(store)..make(note.id);
      String id(String text) => lists
          .byNote(note.id, wall)!
          .lines
          .firstWhere((l) => l.text == text)
          .id;
      final eggs = id('Eggs');
      final cake = id('Cake');
      // A new Line is Once (obf-1356): Eggs gets a time to stay struck.
      lists
        ..setReappear(eggs, Reappear.after(1, ReappearUnit.week))
        ..check(eggs, wall)
        ..setReappear(cake, Reappear.once)
        ..check(cake, wall);
      final lines = NoteShare.taskLines(store, note.id, wall);
      expect(NoteShare.taskList(lines!), '- [ ] Milk\n- [ ] Tea\n- [x] Eggs');
    });

    test('a Checklist with a Routine as checked for the Occurrence now', () {
      final note = Notes(store).capture('Pills\nBlue\n✓ Red');
      Checklists(store).make(note.id);
      expect(
        NoteShare.taskList(NoteShare.taskLines(store, note.id, wall)!),
        '- [ ] Blue\n- [x] Red',
      );
      Routines(store).spawn(
        note.id,
        Schedule(
          start: Day(2026, 1, 1),
          times: const [],
          rule: Recurrence(frequency: Frequency.daily),
        ),
      );
      // Every Occurrence starts with no Line checked, as its card shows.
      expect(
        NoteShare.taskList(NoteShare.taskLines(store, note.id, wall)!),
        '- [ ] Blue\n- [ ] Red',
      );
    });

    test('a plain Note has none', () {
      final note = Notes(store).capture('Milk\nEggs');
      expect(NoteShare.taskLines(store, note.id, wall), isNull);
    });

    test('pasted into a formatted text it gives the same boxes', () {
      final notes = Notes(store);
      final note = notes.capture('Trip\nTent\n ✓ Pegs\n Poles\n✓ Map');
      Checklists(store).make(note.id);
      final copied = NoteShare.taskList(
        NoteShare.taskLines(store, note.id, wall)!,
      );
      expect(
        Markdown.taskBoxes(copied, 0, copied.length).text,
        '- ☐ Tent\n  - ✅ Pegs\n  - ☐ Poles\n- ✅ Map',
      );
    });
  });
}
