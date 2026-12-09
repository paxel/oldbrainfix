import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'shared_areas_test.dart' show exchange, ticking;

/// Stand-ins for photos and recordings: a JPEG start, so the store keeps
/// the photo as it is, then [n].
Uint8List photo(int n) => Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9, n]);
Uint8List voice(int n) => Uint8List.fromList([0x52, 0x49, 0x46, 0x46, n]);

/// The blobs [to] lacks, carried over from [from], as a LAN session
/// fetches them after the entries.
void carryBlobs(Store from, Store to) {
  for (final ref in to.missingBlobs()) {
    final (kind, hash) = splitBlobRef(ref);
    if (from.blob(kind, hash) case final bytes?) to.putBlob(kind, hash, bytes);
  }
}

/// [exchange] with the blobs after it, both ways.
void syncAll(Store joiner, Store host) {
  exchange(joiner, host);
  carryBlobs(host, joiner);
  carryBlobs(joiner, host);
}

List<String> found(Store store, String query) => [
  for (final n in Search(store).notes(query)) n.id,
];

/// [text] as a block read out of a file puts it into a plain Note's text
/// (obf-1234).
String extracted(String text) => '${ExtractedText.header}\n$text';

DateTime _wall(DateTime utc) => utc;

void main() {
  late DateTime Function() clock;
  late Store ann;
  late Notes notes;

  setUp(() {
    clock = ticking();
    ann = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ann');
    notes = Notes(ann);
  });
  tearDown(() => ann.close());

  /// The text of a Note captured by [withTexts], its texts read out.
  final dentist =
      'Dentist\n\n${extracted('Dr. Weber, Mon 9-12')}\n\n'
      '${extracted('Bring the old X-ray')}';

  /// A Note with a photo and a recording, filed into [place] when given;
  /// with [old], their texts beside them as versions before obf-1234 kept
  /// them, else read out into its text.
  ({String note, String photo, String recording}) withTexts(
    Store store, {
    String? place,
    int n = 1,
    bool old = false,
  }) {
    final notes = Notes(store);
    final note = notes.capture(
      'Dentist',
      place: place,
      photos: [photo(n)],
      recordings: [voice(n)],
    );
    final p = note.photos.single;
    final r = note.recordings.single;
    if (old) {
      store
        ..append(note.id, NoteKeys.ocr(p), 'Dr. Weber, Mon 9-12')
        ..append(note.id, NoteKeys.transcript(r), 'Bring the old X-ray');
    } else {
      notes
        ..setPhotoText(note.id, p, 'Dr. Weber, Mon 9-12')
        ..setTranscript(note.id, r, 'Bring the old X-ray');
    }
    return (note: note.id, photo: p, recording: r);
  }

  group('removing a photo or recording', () {
    test('the photo and the recording go and the text read out of them '
        'stays in the Note\'s text, where search finds it', () {
      final m = withTexts(ann);
      expect(notes.byId(m.note)!.text, dentist);
      expect(notes.mayRemovePhoto(m.note, m.photo), isTrue);
      expect(notes.mayRemoveRecording(m.note, m.recording), isTrue);
      var mark = ann.currentSeq();
      notes.removePhoto(m.note, m.photo);
      expect(
        [for (final e in ann.entriesAfter(mark)) e.field],
        [NoteKeys.photo(m.photo)],
        reason: 'the photo\'s field alone',
      );
      mark = ann.currentSeq();
      notes.removeRecording(m.note, m.recording);
      expect(
        [for (final e in ann.entriesAfter(mark)) e.field],
        [NoteKeys.audio(m.recording)],
        reason: 'the recording\'s field alone',
      );
      final note = notes.byId(m.note)!;
      expect(note.photos, isEmpty);
      expect(note.recordings, isEmpty);
      expect(note.text, dentist);
      expect(note.removedPhotos, isEmpty);
      expect(note.removedRecordings, isEmpty);
      expect(note.photoTexts, isEmpty);
      expect(note.transcripts, isEmpty);
      expect(note.removedTranscripts, isEmpty);
      expect(notes.photoBytes(m.photo), isNull);
      expect(notes.recordingBytes(m.recording), isNull);
      expect(ann.missingBlobs(), isEmpty, reason: 'not wanted back');
      expect(ann.knowsBlob('photo/${m.photo}'), isFalse);
      expect(found(ann, 'weber'), [m.note]);
      expect(found(ann, 'x-ray'), [m.note]);
      expect(notes.mayRemovePhoto(m.note, m.photo), isFalse);
      // An edit like any other: the null is in the log.
      expect(ann.current(m.note, NoteKeys.photo(m.photo)), isNull);
      expect(ann.history(m.note).last.field, NoteKeys.audio(m.recording));
    });

    test('a photo or recording goes whether it was read or not, and '
        'nothing is left of it', () {
      final note = notes.capture(
        '',
        photos: [photo(1), photo(2)],
        recordings: [voice(1)],
      );
      final [p1, p2] = note.photos;
      final r = note.recordings.single;
      expect(notes.setPhotoText(note.id, p2, '   '), isTrue);
      expect(
        () => notes.removePhoto(note.id, r),
        throwsArgumentError,
        reason: 'a recording is no photo',
      );
      expect(notes.mayRemovePhoto('note:none', p1), isFalse);
      for (final hash in [p1, p2]) {
        expect(notes.mayRemovePhoto(note.id, hash), isTrue);
        notes.removePhoto(note.id, hash);
        expect(notes.photoBytes(hash), isNull);
      }
      final other = notes.capture('Hum', recordings: [voice(2)]);
      final heard = other.recordings.single;
      notes.setTranscript(other.id, heard, 'Words');
      for (final (id, hash) in [(note.id, r), (other.id, heard)]) {
        expect(notes.mayRemoveRecording(id, hash), isTrue);
        notes.removeRecording(id, hash);
        final read = notes.byId(id)!;
        expect(read.recordings, isEmpty);
        expect(read.removedRecordings, isEmpty);
        expect(read.removedTranscripts, isEmpty);
        expect(notes.recordingBytes(hash), isNull);
      }
      final read = notes.byId(note.id)!;
      expect(read.photos, isEmpty);
      expect(read.removedPhotos, isEmpty);
      expect(read.text, isEmpty);
      expect(notes.byId(other.id)!.text, 'Hum\n\n${extracted('Words')}');
      expect(
        () => notes.removeRecording(note.id, r),
        throwsArgumentError,
        reason: 'gone already',
      );
      expect(notes.mayRemoveRecording('note:none', r), isFalse);
    });

    test('a Transcript a version before kept beside its removed recording '
        'does not name the Note; search finds it, and it is moved into the '
        'Note\'s text', () {
      final note = notes.capture('', recordings: [voice(1)]);
      final r = note.recordings.single;
      ann.append(
        note.id,
        NoteKeys.transcript(r),
        'Call the bank\nabout the loan',
      );
      notes.removeRecording(note.id, r);
      var read = notes.byId(note.id)!;
      expect(read.text, isEmpty);
      expect(read.removedRecordings, [r]);
      expect(read.shownName, isEmpty);
      expect(read.calendarText, isEmpty);
      expect(read.wordless, Wordless.voiceRecording);
      expect(found(ann, 'loan'), [note.id]);
      expect(notes.moveExtractedTexts(_wall), 1);
      read = notes.byId(note.id)!;
      expect(read.text, extracted('Call the bank\nabout the loan'));
      expect(read.removedRecordings, isEmpty);
      expect(read.transcripts, isEmpty);
      expect(found(ann, 'loan'), [note.id]);
    });

    test('the words read out are edited and deleted as typed text, and '
        'not read out again', () {
      final m = withTexts(ann);
      notes.removePhoto(m.note, m.photo);
      expect(found(ann, 'weber'), [m.note]);
      final tuesday = 'Dentist\n\n${extracted('Dr. Weber, Tue 9-12')}';
      notes.edit(m.note, tuesday);
      expect(notes.byId(m.note)!.text, tuesday);
      notes.edit(m.note, 'Dentist');
      final note = notes.byId(m.note)!;
      expect(note.text, 'Dentist');
      expect(note.photoTexts, isEmpty);
      expect(note.transcripts, isEmpty);
      expect(found(ann, 'weber'), isEmpty);
      expect(found(ann, 'x-ray'), isEmpty);
      expect(notes.untranscribed(), isEmpty, reason: 'read once');
      expect(notes.moveExtractedTexts(_wall), 0);
      expect(notes.byId(m.note)!.text, 'Dentist');
    });

    test('a text in a format not known here takes nothing read out, while '
        'its photo and recording go all the same', () {
      final note = notes.capture(
        'Dentist',
        photos: [photo(1)],
        recordings: [voice(1)],
      );
      final p = note.photos.single;
      final r = note.recordings.single;
      const future = '{"format":"x-future","text":"T"}';
      ann.append(note.id, NoteKeys.text, future);
      final mark = ann.currentSeq();
      expect(notes.setPhotoText(note.id, p, 'Dr. Weber'), isFalse);
      expect(ann.entriesAfter(mark), isEmpty, reason: 'nothing written');
      expect(notes.mayRemovePhoto(note.id, p), isTrue);
      expect(notes.mayRemoveRecording(note.id, r), isTrue);
      notes
        ..removePhoto(note.id, p)
        ..removeRecording(note.id, r);
      expect(
        [for (final e in ann.entriesAfter(mark)) e.field],
        [NoteKeys.photo(p), NoteKeys.audio(r)],
      );
      expect(ann.current(note.id, NoteKeys.text), future);
    });

    test('a recording or photo removed before keeps its text beside the '
        'Note as it was, until it is moved into the Note\'s text', () {
      final m = withTexts(ann, old: true);
      // As versions before obf-1084 wrote a removal.
      ann.append(m.note, NoteKeys.photo(m.photo), null);
      ann.append(m.note, NoteKeys.audio(m.recording), null);
      var note = notes.byId(m.note)!;
      expect(note.text, 'Dentist');
      expect(note.removedPhotos, [m.photo]);
      expect(note.removedRecordings, [m.recording]);
      expect(note.photoTexts, {m.photo: 'Dr. Weber, Mon 9-12'});
      expect(note.transcripts, {m.recording: 'Bring the old X-ray'});
      expect(found(ann, 'weber'), [m.note]);
      expect(notes.moveExtractedTexts(_wall), 1);
      note = notes.byId(m.note)!;
      expect(note.text, dentist);
      expect(note.removedPhotos, isEmpty);
      expect(note.removedRecordings, isEmpty);
      expect(note.photoTexts, isEmpty);
      expect(note.transcripts, isEmpty);
      expect(found(ann, 'weber'), [m.note]);
    });

    test('the bytes stay while another Note shows the same photo', () {
      final m = withTexts(ann);
      final other = notes.capture('Same card', photos: [photo(1)]);
      expect(other.photos, [m.photo]);
      notes.removePhoto(m.note, m.photo);
      expect(notes.photoBytes(m.photo), photo(1));
      expect(ann.removedBlobs(), isEmpty);
      expect(notes.byId(other.id)!.photos, [m.photo]);
    });

    test('a merged Note keeps the text in its Section', () {
      final m = withTexts(ann);
      final target = notes.capture('Health');
      notes.merge(m.note, target.id);
      expect(notes.mayRemovePhoto(m.note, m.photo), isTrue);
      notes.removePhoto(m.note, m.photo);
      notes.removeRecording(m.note, m.recording);
      final section = notes.sections(target.id).single;
      expect(section.photos, isEmpty);
      expect(section.text, dentist);
      expect(section.removedPhotos, isEmpty);
      expect(section.photoTexts, isEmpty);
      expect(section.recordings, isEmpty);
      expect(section.removedRecordings, isEmpty);
      expect(section.transcripts, isEmpty);
      expect(notes.byId(target.id)!.text, 'Health');
      expect(notes.photoBytes(m.photo), isNull);
      expect(found(ann, 'weber'), [target.id]);
    });

    test('the removal reaches the user\'s other Device, which lets the '
        'bytes go', () {
      final desk = Store.inMemory(clock: clock)
        ..applyProfileDefaults(name: 'Ann');
      addTearDown(desk.close);
      final m = withTexts(ann);
      syncAll(desk, ann);
      expect(desk.photo(m.photo), isNotNull);
      expect(desk.audio(m.recording), isNotNull);
      notes.removePhoto(m.note, m.photo);
      syncAll(desk, ann);
      Notes(desk).removeRecording(m.note, m.recording);
      syncAll(desk, ann);
      for (final store in [ann, desk]) {
        final note = Notes(store).byId(m.note)!;
        expect(note.photos, isEmpty);
        expect(note.recordings, isEmpty);
        expect(note.text, dentist);
        expect(note.photoTexts, isEmpty);
        expect(note.removedRecordings, isEmpty);
        expect(note.transcripts, isEmpty);
        expect(store.photo(m.photo), isNull);
        expect(store.audio(m.recording), isNull);
        expect(store.missingBlobs(), isEmpty);
        expect(found(store, 'weber'), [m.note]);
        expect(found(store, 'x-ray'), [m.note]);
      }
    });

    test('texts read out on two Devices at once are a Conflict of the text '
        'that keeps both; photos removed meanwhile are none', () {
      final desk = Store.inMemory(clock: clock)
        ..applyProfileDefaults(name: 'Ann');
      addTearDown(desk.close);
      final note = notes.capture('Dentist', photos: [photo(1), photo(2)]);
      final [p1, p2] = note.photos;
      syncAll(desk, ann);
      notes
        ..setPhotoText(note.id, p1, 'Dr. Weber, Mon 9-12')
        ..removePhoto(note.id, p1);
      Notes(desk)
        ..setPhotoText(note.id, p2, 'Room 4')
        ..removePhoto(note.id, p2);
      syncAll(desk, ann);
      final conflict = ann.conflictOn(note.id, NoteKeys.text);
      expect(
        {for (final v in conflict!.versions) v.text.text},
        {
          'Dentist\n\n${extracted('Dr. Weber, Mon 9-12')}',
          'Dentist\n\n${extracted('Room 4')}',
        },
      );
      expect(ann.conflictOn(note.id, NoteKeys.photo(p1)), isNull);
      expect(ann.conflictOn(note.id, NoteKeys.photo(p2)), isNull);
      expect(notes.byId(note.id)!.photos, isEmpty);
    });

    test('a removed photo leaves the shared folder', () async {
      final desk = Store.inMemory(clock: clock)
        ..applyProfileDefaults(name: 'Ann');
      addTearDown(desk.close);
      exchange(desk, ann);
      final folder = MemorySyncFolder();
      final m = withTexts(ann);
      await folderSync(ann, folder);
      final names = {...folder.dirs['blobs']!.keys};
      expect(names, hasLength(2));
      await folderSync(desk, folder);
      expect(desk.photo(m.photo), isNotNull);
      notes.removePhoto(m.note, m.photo);
      await folderSync(ann, folder);
      expect(folder.dirs['blobs']!.keys, hasLength(1));
      await folderSync(desk, folder);
      expect(desk.photo(m.photo), isNull);
      expect(desk.audio(m.recording), isNotNull);
      expect(Notes(desk).byId(m.note)!.text, dentist);
    });
  });

  group('in a Shared Area', () {
    late Store ben;
    late String area;
    late String private;

    setUp(() {
      ben = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ben');
      final places = Places(ann);
      area = ann.share(places.addArea('Household').id);
      private = places.addArea('Health').id;
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    });
    tearDown(() => ben.close());

    test('a Manager\'s removal reaches a Member, who lets the bytes go', () {
      final m = withTexts(ann, place: area);
      syncAll(ben, ann);
      expect(ben.photo(m.photo), isNotNull);
      expect(Notes(ben).mayRemovePhoto(m.note, m.photo), isFalse);
      notes.removePhoto(m.note, m.photo);
      syncAll(ben, ann);
      final note = Notes(ben).byId(m.note)!;
      expect(note.photos, isEmpty);
      expect(note.text, dentist);
      expect(note.photoTexts, isEmpty);
      expect(ben.photo(m.photo), isNull);
      expect(ben.missingBlobs(), isEmpty);
      expect(found(ben, 'weber'), [m.note]);
    });

    test('a Member removes from their own Note, a Manager from anyone\'s', () {
      final own = withTexts(ben, place: area, n: 2);
      syncAll(ben, ann);
      expect(Notes(ben).mayRemovePhoto(own.note, own.photo), isTrue);
      Notes(ben).removePhoto(own.note, own.photo);
      syncAll(ben, ann);
      expect(notes.mayRemoveRecording(own.note, own.recording), isTrue);
      notes.removeRecording(own.note, own.recording);
      syncAll(ben, ann);
      for (final store in [ann, ben]) {
        final note = Notes(store).byId(own.note)!;
        expect(note.text, dentist);
        expect(note.photoTexts, isEmpty);
        expect(note.transcripts, isEmpty);
        expect(store.photo(own.photo), isNull);
        expect(store.audio(own.recording), isNull);
      }
    });

    test('a Member\'s removal of the Transcript a version before kept '
        'beside another\'s removed recording is ignored everywhere', () {
      final m = withTexts(ann, place: area, old: true);
      notes.removeRecording(m.note, m.recording);
      syncAll(ben, ann);
      // As a modified app would write it.
      ben.append(m.note, NoteKeys.transcript(m.recording), null);
      syncAll(ben, ann);
      for (final store in [ann, ben]) {
        final note = Notes(store).byId(m.note)!;
        expect(note.removedRecordings, [m.recording]);
        expect(note.transcripts, {m.recording: 'Bring the old X-ray'});
      }
    });

    test('a Member\'s removal on another\'s Note is refused and, written '
        'all the same, ignored everywhere; the bytes stay', () {
      final m = withTexts(ann, place: area, old: true);
      syncAll(ben, ann);
      expect(Notes(ben).mayRemovePhoto(m.note, m.photo), isFalse);
      final mark = ben.currentSeq();
      expect(() => Notes(ben).removePhoto(m.note, m.photo), throwsStateError);
      expect(
        () => Notes(ben).removeRecording(m.note, m.recording),
        throwsStateError,
      );
      expect(ben.entriesAfter(mark), isEmpty, reason: 'nothing written');
      // As a modified app would write it.
      ben.append(m.note, NoteKeys.text, StoredText.plain('Gone').encode());
      ben.append(m.note, NoteKeys.ocr(m.photo), null);
      ben.append(m.note, NoteKeys.photo(m.photo), null);
      ben.dropRemovedBlobs();
      syncAll(ben, ann);
      for (final store in [ann, ben]) {
        final note = Notes(store).byId(m.note)!;
        expect(note.photos, [m.photo]);
        expect(note.text, 'Dentist');
        expect(note.photoTexts, {m.photo: 'Dr. Weber, Mon 9-12'});
        expect(store.photo(m.photo), isNotNull);
      }
    });

    test('another person\'s removal outside a Shared Area hides the file '
        'but keeps its bytes', () {
      final m = withTexts(ann, place: area);
      syncAll(ben, ann);
      // Ann takes the Note out of the Shared Area; Ben has not seen it
      // and writes a removal as a modified app would.
      notes.file(m.note, private);
      ben.append(m.note, NoteKeys.photo(m.photo), null);
      exchange(ben, ann);
      expect(ann.current(m.note, NoteKeys.photo(m.photo)), isNull);
      expect(ann.removedBlobs(), isEmpty);
      expect(ann.photo(m.photo), photo(1));
    });
  });
}
