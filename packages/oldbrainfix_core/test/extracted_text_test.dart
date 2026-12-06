import 'dart:convert';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'remove_media_test.dart' show extracted, photo, syncAll, voice;
import 'shared_areas_test.dart' show exchange, ticking;

DateTime _wall(DateTime utc) => utc;

NewFile _file(String name, String bytes) =>
    NewFile(name: name, bytes: Uint8List.fromList(utf8.encode(bytes)));

/// Text read out of a Note's file goes into its text (obf-1234).
void main() {
  group('ExtractedText', () {
    test('a block is the header, then the text trimmed, escaped into a '
        'formatted text only', () {
      expect(ExtractedText.header, '-----8<--------\n# Extracted text');
      expect(ExtractedText.scissors, '-----8<--------');
      expect(
        ExtractedText.block(TextFormats.plain, '  2*3\n- x \n'),
        '-----8<--------\n# Extracted text\n2*3\n- x',
      );
      expect(
        ExtractedText.block(TextFormats.markdown, '2*3\n- x'),
        '-----8<--------\n# Extracted text\n2\\*3\n\\- x',
      );
      expect(
        ExtractedText.block(TextFormats.code, ' 2*3\n- x'),
        '-----8<--------\n# Extracted text\n2*3\n- x',
      );
    });

    test('a text that starts with a block names a Note from the first line '
        'with words after its header', () {
      const h = ExtractedText.header;
      expect(ExtractedText.unheaded('$h\nRECEIPT\nTotal'), 'RECEIPT\nTotal');
      expect(
        ExtractedText.unheaded('\n \n$h\n\n  \nRECEIPT\n\nTotal'),
        'RECEIPT\n\nTotal',
      );
      expect(
        ExtractedText.unheaded(
          ' -----8<-------- \r\n# Extracted text '
          '\r\nA',
        ),
        'A',
      );
      // A header right after another one, its block empty, goes too.
      expect(ExtractedText.unheaded('$h\n$h\nA\n$h\nB'), 'A\n$h\nB');
      expect(ExtractedText.unheaded('$h\n \n'), '');
      expect(ExtractedText.unheaded(h), '');
      // Not a block: the scissors alone, or a block after the text.
      expect(
        ExtractedText.unheaded('-----8<--------\nA'),
        '-----8<--------\nA',
      );
      expect(ExtractedText.unheaded('Shed\n\n$h\nA'), 'Shed\n\n$h\nA');
      expect(ExtractedText.unheaded('  \nShed'), '  \nShed');
      expect(ExtractedText.unheaded(''), '');
      expect(ExtractedText.nameStart('$h\r\n\r\nA'), h.length + 4);
      expect(ExtractedText.nameStart('Shed'), 0);
      expect(ExtractedText.nameStart(h), h.length);
    });

    test('a block goes after the text, a blank line between, or is the '
        'whole of a blank one', () {
      expect(ExtractedText.append('', 'B'), 'B');
      expect(ExtractedText.append(' \n\t', 'B'), 'B');
      expect(ExtractedText.append('Hi', 'B'), 'Hi\n\nB');
      expect(ExtractedText.append('  Hi  \n\n\n', 'B'), '  Hi\n\nB');
    });

    test('appended gives what was added after the text a field showed, '
        'its boxes without their ids', () {
      final store = Store.inMemory(clock: ticking());
      addTearDown(store.close);
      final notes = Notes(store);
      final note = notes.capture('☐ milk', photos: [photo(1)]);
      notes.setPhotoText(note.id, note.photos.single, 'Eggs');
      final after = notes.byId(note.id)!.text;
      expect(after, isNot(startsWith('☐ milk')), reason: 'its box has an id');
      expect(ExtractedText.appended(note.shownText, after), extracted('Eggs'));
      expect(ExtractedText.appended('Hi', 'Hi\n\nB'), 'B');
      expect(ExtractedText.appended('Hi  \n', 'Hi\n\nB\n'), 'B');
      expect(ExtractedText.appended('Hi', 'Hi'), '');
      expect(ExtractedText.appended('Hi', 'Ho\n\nB'), '');
      expect(ExtractedText.appended('Hi there', 'Hi'), '');
    });

    test('split gives the text before the first block and each block\'s '
        'text', () {
      var (typed, read) = ExtractedText.split('Milk\nEggs');
      expect(typed, 'Milk\nEggs');
      expect(read, isEmpty);
      (typed, read) = ExtractedText.split(
        'Sugar\n\n${extracted('Salt and tea')}\n\n'
        ' -----8<--------  \n # Extracted text \nMilk\nHoney',
      );
      expect(typed, 'Sugar\n');
      expect(read, ['Salt and tea\n', 'Milk\nHoney']);
      (typed, read) = ExtractedText.split(extracted('Tea'));
      expect(typed, '');
      expect(read, ['Tea']);
      // The scissors alone, or the heading alone, is no block.
      for (final text in [
        'A\n-----8<--------\nB',
        'A\n# Extracted text\nB',
        'A\n-----8<--------',
      ]) {
        (typed, read) = ExtractedText.split(text);
        expect(typed, text);
        expect(read, isEmpty);
      }
    });
  });

  group('formatted text read out (obf-1235)', () {
    test('a Markdown block goes in as written, a plain one into a Note '
        'not formatted as it reads', () {
      expect(
        ExtractedText.markdownBlock(TextFormats.plain, ' # A\n\\* b '),
        '${ExtractedText.header}\n# A\n\\* b',
      );
      expect(
        ExtractedText.markdownBlock(TextFormats.plain, 'a \\* b'),
        '${ExtractedText.header}\na * b',
      );
      expect(
        ExtractedText.markdownBlock(TextFormats.markdown, 'a \\* b'),
        '${ExtractedText.header}\na \\* b',
      );
    });

    test('a plain Note with a formatted block offers formatted text', () {
      const h = ExtractedText.header;
      expect(ExtractedText.offersFormatting('plain', 'x\n\n$h\n# A'), isTrue);
      expect(ExtractedText.offersFormatting('markdown', '$h\n# A'), isFalse);
      expect(
        ExtractedText.offersFormatting('plain', '# typed\n\n$h\nb'),
        isFalse,
      );
      expect(ExtractedText.offersFormatting('plain', '- typed'), isFalse);
    });
  });

  group('reading a file out', () {
    late DateTime Function() clock;
    late Store ann;
    late Notes notes;

    setUp(() {
      clock = ticking();
      ann = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ann');
      notes = Notes(ann);
    });
    tearDown(() => ann.close());

    test('appends a block to a plain, a Markdown and a code Note, escaped '
        'into Markdown only, and nulls the field', () {
      const said = '2*3 = _six_\n- not a list';
      for (final (format, text, body) in [
        (TextFormats.plain, 'Plain', said),
        (TextFormats.markdown, '**Bold**', '2\\*3 = \\_six\\_\n\\- not a list'),
        (TextFormats.code, 'x = 1;', said),
      ]) {
        final note = notes.capture(
          text,
          format: format,
          recordings: [voice(format.length)],
        );
        final hash = note.recordings.single;
        final mark = ann.currentSeq();
        expect(notes.setTranscript(note.id, hash, '  $said \n'), isTrue);
        final read = notes.byId(note.id)!;
        expect(read.textFormat, format);
        expect(read.text, '$text\n\n${ExtractedText.header}\n$body');
        expect(
          [for (final e in ann.entriesAfter(mark)) (e.field, e.value)],
          unorderedEquals([
            (NoteKeys.text, StoredText.of(format, read.text).encode()),
            (NoteKeys.transcript(hash), null),
          ]),
        );
        expect(read.transcripts, isEmpty);
        expect(read.removedTranscripts, [hash]);
      }
      expect(notes.untranscribed(), isEmpty);
    });

    test('the text of a Word document goes in as Markdown, a text '
        "file's escaped into a formatted Note (obf-1235)", () {
      const read = '# Lease\n**900** \\* 2';
      for (final (format, docx, txt) in [
        (TextFormats.plain, read, read),
        (TextFormats.markdown, read, '\\# Lease\n\\*\\*900\\*\\* \\\\\\* 2'),
      ]) {
        final note = notes.capture(
          'Lease',
          format: format,
          files: [_file('Lease.docx', 'docx'), _file('Lease.txt', 'txt')],
        );
        for (final file in note.attachments) {
          notes.setAttachmentText(note.id, file.hash, read);
        }
        final blocks = ExtractedText.split(notes.byId(note.id)!.text).$2;
        final byName = {
          for (final (i, file) in note.attachments.indexed)
            file.name: blocks[i].trim(),
        };
        expect(byName, {'Lease.docx': docx, 'Lease.txt': txt}, reason: format);
      }
    });

    test('a Word document without formats goes into a plain Note as it '
        'reads (obf-1235)', () {
      final note = notes.capture('Shed', files: [_file('a.docx', 'x')]);
      notes.setAttachmentText(
        note.id,
        note.attachments.single.hash,
        '3 \\* 4\n\\- x',
      );
      expect(
        notes.byId(note.id)!.text,
        'Shed\n\n${ExtractedText.header}\n3 * 4\n- x',
      );
    });

    test('a Markdown Note shows the text read out as it was said', () {
      final note = notes.capture(
        '**Todo**',
        format: TextFormats.markdown,
        photos: [photo(1)],
      );
      notes.setPhotoText(note.id, note.photos.single, '2*3 and #tag\n- x');
      expect(
        notes.byId(note.id)!.visibleText,
        endsWith('Extracted text\n2*3 and #tag\n- x'),
      );
    });

    test('gives an empty Note the block as its whole text, named by its '
        'first line with words', () {
      final note = notes.capture('', photos: [photo(1)]);
      expect(notes.byId(note.id)!.shownName, isEmpty);
      notes.setPhotoText(note.id, note.photos.single, 'RECEIPT\nTotal 12,50');
      final read = notes.byId(note.id)!;
      expect(read.text, extracted('RECEIPT\nTotal 12,50'));
      expect(read.shownName, 'RECEIPT\nTotal 12,50');
      expect(read.calendarText, 'RECEIPT\nTotal 12,50');
      expect([for (final n in Search(ann).notes('total 12')) n.id], [note.id]);
    });

    test('with no words appends nothing and marks the file read', () {
      final note = notes.capture(
        'Shed',
        photos: [photo(1)],
        recordings: [voice(1)],
        files: [_file('Blank.txt', 'blank')],
      );
      final p = note.photos.single;
      final r = note.recordings.single;
      final f = note.attachments.single.hash;
      expect(notes.unreadPhotos(), hasLength(1));
      expect(notes.untranscribed(), hasLength(1));
      expect(notes.unreadAttachments(computer: true), hasLength(1));
      final mark = ann.currentSeq();
      expect(notes.setPhotoText(note.id, p, ''), isTrue);
      expect(notes.setTranscript(note.id, r, ' \n '), isTrue);
      expect(notes.setAttachmentText(note.id, f, '\n\n'), isTrue);
      expect(
        [for (final e in ann.entriesAfter(mark)) (e.field, e.value)],
        [
          (NoteKeys.ocr(p), null),
          (NoteKeys.transcript(r), null),
          (NoteKeys.fileText(f), null),
        ],
      );
      final read = notes.byId(note.id)!;
      expect(read.text, 'Shed');
      expect(read.removedPhotoTexts, [p]);
      expect(read.removedTranscripts, [r]);
      expect(read.removedAttachmentTexts, [f]);
      expect(notes.unreadPhotos(), isEmpty);
      expect(notes.untranscribed(), isEmpty);
      expect(notes.unreadAttachments(computer: true), isEmpty);
    });

    test('read again adds one more block, the earlier one as edited', () {
      final note = notes.capture('Card', photos: [photo(1)]);
      final p = note.photos.single;
      notes.setPhotoText(note.id, p, 'Dr. Weber');
      notes.edit(note.id, 'Card\n\n${extracted('Dr. Weber, Mon 9-12')}');
      notes.setPhotoText(note.id, p, 'Dr. Weber');
      expect(
        notes.byId(note.id)!.text,
        'Card\n\n${extracted('Dr. Weber, Mon 9-12')}\n\n'
        '${extracted('Dr. Weber')}',
      );
    });

    test('into a merged Note lands in its Section', () {
      final target = notes.capture('Health');
      final merged = notes.capture('Dentist', photos: [photo(1)]);
      notes.merge(merged.id, target.id);
      expect(notes.unreadPhotos(), [
        (noteId: merged.id, hash: merged.photos.single),
      ]);
      notes.setPhotoText(merged.id, merged.photos.single, 'Room 12');
      expect(
        notes.sections(target.id).single.text,
        'Dentist\n\n${extracted('Room 12')}',
      );
      expect(notes.byId(target.id)!.text, 'Health');
    });

    test('is refused for a text in a format not known here, which writes '
        'nothing and leaves the files out of the lists', () {
      final note = notes.capture(
        'Shed',
        photos: [photo(1)],
        recordings: [voice(1)],
        files: [_file('Lease.txt', 'lease')],
      );
      const future = '{"format":"x-future","text":"T"}';
      ann.append(note.id, NoteKeys.text, future);
      expect(notes.byId(note.id)!.textEditable, isFalse);
      expect(notes.unreadPhotos(), isEmpty);
      expect(notes.untranscribed(), isEmpty);
      expect(notes.unreadAttachments(computer: true), isEmpty);
      final mark = ann.currentSeq();
      expect(notes.setPhotoText(note.id, note.photos.single, 'A'), isFalse);
      expect(
        notes.setTranscript(note.id, note.recordings.single, 'B'),
        isFalse,
      );
      expect(
        notes.setAttachmentText(note.id, note.attachments.single.hash, 'C'),
        isFalse,
      );
      expect(ann.entriesAfter(mark), isEmpty, reason: 'nothing written');
      expect(ann.current(note.id, NoteKeys.text), future);
    });

    test('removing a photo, recording or file leaves the text read out of '
        'it alone', () {
      final note = notes.capture(
        'Shed',
        photos: [photo(1)],
        recordings: [voice(1)],
        files: [_file('Lease.txt', 'lease')],
      );
      final p = note.photos.single;
      final r = note.recordings.single;
      final f = note.attachments.single.hash;
      notes
        ..setPhotoText(note.id, p, 'Photo')
        ..setTranscript(note.id, r, 'Voice')
        ..setAttachmentText(note.id, f, 'File');
      final text = notes.byId(note.id)!.text;
      expect(
        text,
        'Shed\n\n${extracted('Photo')}\n\n${extracted('Voice')}\n\n'
        '${extracted('File')}',
      );
      final mark = ann.currentSeq();
      notes
        ..removePhoto(note.id, p)
        ..removeRecording(note.id, r)
        ..removeAttachment(note.id, f);
      expect(
        [for (final e in ann.entriesAfter(mark)) (e.field, e.value)],
        [
          (NoteKeys.photo(p), null),
          (NoteKeys.audio(r), null),
          (NoteKeys.file(f), null),
        ],
      );
      final read = notes.byId(note.id)!;
      expect(read.text, text);
      expect(read.photos, isEmpty);
      expect(read.recordings, isEmpty);
      expect(read.attachments, isEmpty);
    });
  });

  group('in a Shared Area', () {
    late Store ann;
    late Store ben;
    late String area;

    setUp(() {
      final clock = ticking();
      ann = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ann');
      ben = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ben');
      area = ann.share(Places(ann).addArea('Household').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    });
    tearDown(() {
      ann.close();
      ben.close();
    });

    test('a Member\'s Device reads nothing into another person\'s Note, '
        'leaving it to the owner\'s; into their own it does', () {
      final hers = Notes(ann).capture(
        'Shed',
        place: area,
        photos: [photo(1)],
        recordings: [voice(1)],
        files: [_file('Lease.txt', 'lease')],
      );
      final his = Notes(ben).capture(
        'Garage',
        place: area,
        photos: [photo(2)],
        recordings: [voice(2)],
        files: [_file('Bill.txt', 'bill')],
      );
      syncAll(ben, ann);
      List<String> listed(Store store) => [
        for (final w in [
          ...Notes(store).unreadPhotos(),
          ...Notes(store).untranscribed(),
          ...Notes(store).unreadAttachments(computer: true),
        ])
          w.noteId,
      ];
      expect(listed(ben), [his.id, his.id, his.id]);
      expect(listed(ann), containsAllInOrder([his.id, hers.id]));
      expect(listed(ann).where((id) => id == hers.id), hasLength(3));

      final theirs = Notes(ben);
      final mark = ben.currentSeq();
      expect(
        theirs.setPhotoText(hers.id, hers.photos.single, 'Photo'),
        isFalse,
      );
      expect(
        theirs.setTranscript(hers.id, hers.recordings.single, 'Voice'),
        isFalse,
      );
      expect(
        theirs.setAttachmentText(hers.id, hers.attachments.single.hash, 'File'),
        isFalse,
      );
      expect(ben.entriesAfter(mark), isEmpty, reason: 'nothing written');

      expect(theirs.setPhotoText(his.id, his.photos.single, 'Mine'), isTrue);
      expect(theirs.byId(his.id)!.text, 'Garage\n\n${extracted('Mine')}');

      syncAll(ben, ann);
      expect(Notes(ann).byId(hers.id)!.text, 'Shed');
      expect(listed(ann).where((id) => id == hers.id), hasLength(3));
      expect(
        Notes(ann).setPhotoText(hers.id, hers.photos.single, 'Photo'),
        isTrue,
      );
      syncAll(ben, ann);
      expect(Notes(ben).byId(hers.id)!.text, 'Shed\n\n${extracted('Photo')}');
    });

    test('a text a Member\'s Device wrote beside another person\'s file is '
        'ignored: never moved into her text, the file left for her Device; '
        'on his own Note it is moved', () {
      final hers = Notes(ann).capture(
        'Shed',
        place: area,
        photos: [photo(1)],
        recordings: [voice(1)],
        files: [_file('Lease.txt', 'lease')],
      );
      final his = Notes(ben).capture('Garage', place: area, photos: [photo(2)]);
      syncAll(ben, ann);
      // As a version before obf-1234 or a modified app would write them.
      ben
        ..append(hers.id, NoteKeys.ocr(hers.photos.single), 'Rude')
        ..append(hers.id, NoteKeys.transcript(hers.recordings.single), 'Rude')
        ..append(
          hers.id,
          NoteKeys.fileText(hers.attachments.single.hash),
          'Rude',
        )
        ..append(his.id, NoteKeys.ocr(his.photos.single), 'His');
      syncAll(ben, ann);
      for (final store in [ann, ben]) {
        final note = Notes(store).byId(hers.id)!;
        expect(note.text, 'Shed');
        expect(note.photoTexts, isEmpty);
        expect(note.transcripts, isEmpty);
        expect(note.attachmentTexts, isEmpty);
        expect([for (final n in Search(store).notes('Rude')) n.id], isEmpty);
      }
      expect(Notes(ben).moveExtractedTexts(_wall), 1, reason: 'his own');
      syncAll(ben, ann);
      final mark = ann.currentSeq();
      expect(Notes(ann).moveExtractedTexts(_wall), 0);
      expect(ann.entriesAfter(mark), isEmpty, reason: 'nothing written');

      final notes = Notes(ann);
      expect(notes.unreadPhotos(), [
        (noteId: hers.id, hash: hers.photos.single),
      ]);
      expect(notes.untranscribed(), [
        (noteId: hers.id, hash: hers.recordings.single),
      ]);
      expect(notes.unreadAttachments(computer: true), [
        (noteId: hers.id, hash: hers.attachments.single.hash),
      ]);
      expect(notes.setPhotoText(hers.id, hers.photos.single, 'Photo'), isTrue);
      expect(
        notes.setTranscript(hers.id, hers.recordings.single, 'Voice'),
        isTrue,
      );
      expect(
        notes.setAttachmentText(hers.id, hers.attachments.single.hash, 'File'),
        isTrue,
      );
      syncAll(ben, ann);
      for (final store in [ann, ben]) {
        final read = Notes(store);
        expect(
          read.byId(hers.id)!.text,
          'Shed\n\n${extracted('Photo')}\n\n${extracted('Voice')}\n\n'
          '${extracted('File')}',
        );
        expect(read.byId(his.id)!.text, 'Garage\n\n${extracted('His')}');
        expect(read.moveExtractedTexts(_wall), 0);
      }
    });
  });

  group('moving the texts versions before kept beside the files', () {
    late DateTime Function() clock;
    late Store ann;
    late Notes notes;

    setUp(() {
      clock = ticking();
      ann = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ann');
      notes = Notes(ann);
    });
    tearDown(() => ann.close());

    /// A Note in [format] holding a photo, a recording and a file.
    ({String id, String photo, String recording, String file}) held(
      String text, {
      String format = TextFormats.plain,
      int n = 1,
    }) {
      final note = notes.capture(
        text,
        format: format,
        photos: [photo(n)],
        recordings: [voice(n)],
        files: [_file('Lease $n.txt', 'lease $n')],
      );
      return (
        id: note.id,
        photo: note.photos.single,
        recording: note.recordings.single,
        file: note.attachments.single.hash,
      );
    }

    test('appends each to its Note\'s text, escaped into Markdown only, '
        'nulls them, and does nothing the second time', () {
      final plain = held('Plain');
      final markdown = held('**Bold**', format: TextFormats.markdown, n: 2);
      final code = held('x = 1;', format: TextFormats.code, n: 3);
      for (final note in [plain, markdown, code]) {
        ann.append(note.id, NoteKeys.ocr(note.photo), ' 2*3 ');
      }
      expect(notes.moveExtractedTexts(_wall), 3);
      expect(notes.byId(plain.id)!.text, 'Plain\n\n${extracted('2*3')}');
      expect(
        notes.byId(markdown.id)!.text,
        '**Bold**\n\n${extracted('2\\*3')}',
      );
      expect(notes.byId(code.id)!.text, 'x = 1;\n\n${extracted('2*3')}');
      for (final note in [plain, markdown, code]) {
        final read = notes.byId(note.id)!;
        expect(read.photoTexts, isEmpty);
        expect(read.removedPhotoTexts, [note.photo]);
        expect(ann.current(note.id, NoteKeys.ocr(note.photo)), isNull);
      }
      final mark = ann.currentSeq();
      expect(notes.moveExtractedTexts(_wall), 0);
      expect(ann.entriesAfter(mark), isEmpty);
    });

    test('takes the texts of one Note in the order their fields were first '
        'written', () {
      final note = held('Shed');
      ann
        ..append(note.id, NoteKeys.transcript(note.recording), '')
        ..append(note.id, NoteKeys.fileText(note.file), 'File')
        ..append(note.id, NoteKeys.ocr(note.photo), 'Photo')
        ..append(note.id, NoteKeys.transcript(note.recording), 'Voice');
      final mark = ann.currentSeq();
      expect(notes.moveExtractedTexts(_wall), 1);
      expect(
        notes.byId(note.id)!.text,
        'Shed\n\n${extracted('Voice')}\n\n${extracted('File')}\n\n'
        '${extracted('Photo')}',
      );
      expect(
        [for (final e in ann.entriesAfter(mark)) e.field],
        unorderedEquals([
          NoteKeys.text,
          NoteKeys.transcript(note.recording),
          NoteKeys.fileText(note.file),
          NoteKeys.ocr(note.photo),
        ]),
      );
    });

    test('takes the texts of removed files too', () {
      final note = held('Shed');
      ann
        ..append(note.id, NoteKeys.ocr(note.photo), 'Photo')
        ..append(note.id, NoteKeys.photo(note.photo), null)
        ..append(note.id, NoteKeys.transcript(note.recording), 'Voice')
        ..append(note.id, NoteKeys.audio(note.recording), null)
        ..append(note.id, NoteKeys.fileText(note.file), 'File')
        ..append(note.id, NoteKeys.file(note.file), null);
      var read = notes.byId(note.id)!;
      expect(read.removedPhotos, [note.photo]);
      expect(read.removedRecordings, [note.recording]);
      expect(read.removedAttachments, hasLength(1));
      expect(notes.moveExtractedTexts(_wall), 1);
      read = notes.byId(note.id)!;
      expect(
        read.text,
        'Shed\n\n${extracted('Photo')}\n\n${extracted('Voice')}\n\n'
        '${extracted('File')}',
      );
      expect(read.removedPhotos, isEmpty);
      expect(read.removedRecordings, isEmpty);
      expect(read.removedAttachments, isEmpty);
      expect(read.photoTexts, isEmpty);
      expect(read.transcripts, isEmpty);
      expect(read.attachmentTexts, isEmpty);
    });

    test('leaves an empty text as it is', () {
      final empty = held('Empty');
      final mixed = held('Mixed', n: 2);
      ann
        ..append(empty.id, NoteKeys.ocr(empty.photo), '')
        ..append(empty.id, NoteKeys.transcript(empty.recording), ' \n ')
        ..append(mixed.id, NoteKeys.ocr(mixed.photo), '')
        ..append(mixed.id, NoteKeys.fileText(mixed.file), 'File');
      expect(notes.moveExtractedTexts(_wall), 1);
      expect(notes.byId(empty.id)!.text, 'Empty');
      expect(ann.current(empty.id, NoteKeys.ocr(empty.photo)), '');
      expect(
        ann.current(empty.id, NoteKeys.transcript(empty.recording)),
        ' \n ',
      );
      expect(notes.byId(mixed.id)!.text, 'Mixed\n\n${extracted('File')}');
      expect(ann.current(mixed.id, NoteKeys.ocr(mixed.photo)), '');
      expect(ann.current(mixed.id, NoteKeys.fileText(mixed.file)), isNull);
      expect(notes.moveExtractedTexts(_wall), 0);
    });

    test('skips a Note whose text is in a format not known here', () {
      final note = held('Shed');
      const future = '{"format":"x-future","text":"T"}';
      ann
        ..append(note.id, NoteKeys.text, future)
        ..append(note.id, NoteKeys.ocr(note.photo), 'Photo');
      final mark = ann.currentSeq();
      expect(notes.moveExtractedTexts(_wall), 0);
      expect(ann.entriesAfter(mark), isEmpty);
      expect(ann.current(note.id, NoteKeys.ocr(note.photo)), 'Photo');
      expect(ann.current(note.id, NoteKeys.text), future);
    });

    test('skips another person\'s Note in a Shared Area on a Member\'s '
        'Device; the owner\'s moves it', () {
      final ben = Store.inMemory(clock: clock)
        ..applyProfileDefaults(name: 'Ben');
      addTearDown(ben.close);
      final area = ann.share(Places(ann).addArea('Household').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      final hers = notes.capture('Shed', place: area, photos: [photo(1)]);
      final his = Notes(ben).capture('Garage', place: area, photos: [photo(2)]);
      ann.append(hers.id, NoteKeys.ocr(hers.photos.single), 'Hers');
      ben.append(his.id, NoteKeys.ocr(his.photos.single), 'His');
      syncAll(ben, ann);
      final mark = ben.currentSeq();
      expect(Notes(ben).moveExtractedTexts(_wall), 1, reason: 'his own');
      expect({for (final e in ben.entriesAfter(mark)) e.entity}, {his.id});
      expect(Notes(ben).byId(hers.id)!.text, 'Shed');
      syncAll(ben, ann);
      expect(notes.moveExtractedTexts(_wall), 1, reason: 'hers alone left');
      syncAll(ben, ann);
      for (final store in [ann, ben]) {
        final read = Notes(store);
        expect(read.byId(hers.id)!.text, 'Shed\n\n${extracted('Hers')}');
        expect(read.byId(his.id)!.text, 'Garage\n\n${extracted('His')}');
        expect(read.moveExtractedTexts(_wall), 0);
      }
    });

    test('run on two Devices of one person before they sync, moves each '
        'text once on each', () {
      final desk = Store.inMemory(clock: clock)
        ..applyProfileDefaults(name: 'Ann');
      addTearDown(desk.close);
      final note = held('Shed');
      ann.append(note.id, NoteKeys.ocr(note.photo), 'Photo');
      syncAll(desk, ann);
      expect(notes.moveExtractedTexts(_wall), 1);
      expect(Notes(desk).moveExtractedTexts(_wall), 1);
      syncAll(desk, ann);
      for (final store in [ann, desk]) {
        expect(
          Notes(store).byId(note.id)!.text,
          'Shed\n\n${extracted('Photo')}',
        );
        expect(store.conflictOn(note.id, NoteKeys.text), isNull);
        expect(Notes(store).moveExtractedTexts(_wall), 0);
      }
    });

    test('moves the texts of a Note in the trash too', () {
      final note = held('Old');
      ann.append(note.id, NoteKeys.ocr(note.photo), 'Photo');
      notes.trash(note.id);
      expect(notes.moveExtractedTexts(_wall), 1);
      notes.restore(note.id);
      expect(notes.byId(note.id)!.text, 'Old\n\n${extracted('Photo')}');
    });

    group('of a voice capture owing a Shopping List', () {
      late ShoppingLists lists;
      late String list;

      setUp(() {
        lists = ShoppingLists(ann);
        list = notes.capture('Groceries\nFlour').id;
        lists.make(list);
      });

      List<String> shown() => [
        for (final line in lists.byNote(list, _wall)!.lines) line.text,
      ];

      test('adds the items said', () {
        final voice1 = notes.capture('', recordings: [voice(1)]);
        lists.addVoiceCapture(list, voice1.id, _wall);
        expect(lists.owedTo(voice1.id), list);
        ann.append(
          voice1.id,
          NoteKeys.transcript(voice1.recordings.single),
          'Milk und Eggs',
        );
        expect(notes.moveExtractedTexts(_wall), 1);
        expect(shown(), ['Flour', 'Milk', 'Eggs']);
        expect(lists.owedTo(voice1.id), isNull);
        expect(notes.sections(list).single.text, extracted('Milk und Eggs'));
      });

      test('adds the items said of each of its Transcripts', () {
        final capture = notes.capture('', recordings: [voice(1)]);
        notes.addRecording(capture.id, voice(2));
        final [first, second] = notes.byId(capture.id)!.recordings;
        lists.addVoiceCapture(list, capture.id, _wall);
        ann
          ..append(capture.id, NoteKeys.transcript(first), 'Milk')
          ..append(capture.id, NoteKeys.transcript(second), 'Tea');
        expect(notes.moveExtractedTexts(_wall), 1);
        expect(shown(), ['Flour', 'Milk', 'Tea']);
        expect(lists.owedTo(capture.id), isNull);
      });

      test('still owes those of a recording not transcribed yet', () {
        final capture = notes.capture('', recordings: [voice(1)]);
        notes.addRecording(capture.id, voice(2));
        final [first, _] = notes.byId(capture.id)!.recordings;
        lists.addVoiceCapture(list, capture.id, _wall);
        ann.append(capture.id, NoteKeys.transcript(first), 'Milk');
        expect(notes.moveExtractedTexts(_wall), 1);
        expect(shown(), ['Flour', 'Milk']);
        expect(lists.owedTo(capture.id), list);
      });
    });
  });
}
