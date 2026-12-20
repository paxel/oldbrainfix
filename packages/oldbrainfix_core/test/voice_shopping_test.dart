import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'remove_media_test.dart' show extracted;

/// A recording; [n] tells them apart.
Uint8List _recording(int n) =>
    Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, n]);

DateTime _wall(DateTime utc) => utc;

/// A voice capture said into a Shopping List (#311).
void main() {
  group('The items said in a Transcript', () {
    test('split at commas, "und" and "and", in any case, whole words', () {
      expect(ShoppingLists.spokenItems('Milch, Eier und Brot.'), [
        'Milch',
        'Eier',
        'Brot',
      ]);
      expect(ShoppingLists.spokenItems('milk, eggs, and bread'), [
        'milk',
        'eggs',
        'bread',
      ]);
      expect(ShoppingLists.spokenItems('Butter UND Käse And tea'), [
        'Butter',
        'Käse',
        'tea',
      ]);
      // Part of a word is no "und".
      expect(ShoppingLists.spokenItems('Hundefutter und Brandsalbe'), [
        'Hundefutter',
        'Brandsalbe',
      ]);
      expect(ShoppingLists.spokenItems('sand and candy'), ['sand', 'candy']);
    });

    test('split at pauses, as Whisper marks them, and line breaks', () {
      expect(
        ShoppingLists.spokenItems('Milch. Eier? Brot! Käse; Wurst… Senf\nTee'),
        ['Milch', 'Eier', 'Brot', 'Käse', 'Wurst', 'Senf', 'Tee'],
      );
    });

    test('keep a number with a comma or point in it', () {
      expect(ShoppingLists.spokenItems('1,5 Liter Milch, 2.5 kg Mehl'), [
        '1,5 Liter Milch',
        '2.5 kg Mehl',
      ]);
      expect(ShoppingLists.spokenItems('3, 4'), ['3', '4']);
    });

    test('are trimmed, one space between words, none empty, in order', () {
      expect(ShoppingLists.spokenItems('  Oat\tmilk ,, and , und\n\n'), [
        'Oat milk',
      ]);
      expect(ShoppingLists.spokenItems(''), isEmpty);
      expect(ShoppingLists.spokenItems(' . , und '), isEmpty);
      // A repeat stays: adding it brings nothing twice.
      expect(ShoppingLists.spokenItems('Milch und Milch'), ['Milch', 'Milch']);
    });
  });

  group('A voice capture added to a Shopping List', () {
    late Store store;
    late Notes notes;
    late ShoppingLists lists;
    late String list;

    setUp(() {
      store = Store.inMemory();
      notes = Notes(store);
      lists = ShoppingLists(store);
      list = notes.capture('Groceries\nFlour').id;
      lists.make(list);
    });
    tearDown(() => store.close());

    List<String> shown() => [
      for (final line in lists.byNote(list, _wall)!.lines)
        '${line.struck ? '~' : ''}${line.text}',
    ];

    test('makes its typed lines Lines and stays on the list as a Section, '
        'owing the items said until they are transcribed', () {
      final voice = notes.capture('Sugar', recordings: [_recording(1)]);
      lists.addVoiceCapture(list, voice.id, _wall);

      expect(shown(), ['Flour', 'Sugar']);
      expect(notes.byId(voice.id)?.mergedInto, list);
      expect(notes.sections(list).single.recordings, voice.recordings);
      expect(lists.owedTo(voice.id), list);
      expect(notes.byId(voice.id)?.text, 'Sugar');
    });

    test('adds the items said once its Transcript comes, once', () {
      final voice = notes.capture('', recordings: [_recording(1)]);
      final hash = voice.recordings.single;
      lists.addVoiceCapture(list, voice.id, _wall);
      expect(lists.addOwedLines(voice.id, '', _wall), isEmpty);
      expect(shown(), ['Flour']);
      expect(lists.owedTo(voice.id), list, reason: 'still waits');

      const said = 'Butter, flour und Eier';
      expect(notes.setTranscript(voice.id, hash, said), isTrue);
      lists.addOwedLines(voice.id, said, _wall);
      expect(shown(), ['Flour', 'Butter', 'Eier']);
      expect(lists.owedTo(voice.id), isNull);
      expect(notes.byId(voice.id)?.text, extracted(said));

      // Struck, and transcribed again: it stays struck.
      final butter = lists
          .byNote(list, _wall)!
          .lines
          .firstWhere((l) => l.text == 'Butter');
      // A time set, as a new Line is Once (obf-1356).
      lists.setReappear(butter.id, Reappear.after(1, ReappearUnit.week));
      lists.check(butter.id, _wall);
      notes.setTranscript(voice.id, hash, 'Butter und Tee');
      expect(lists.addOwedLines(voice.id, 'Butter und Tee', _wall), isEmpty);
      expect(shown(), ['Flour', 'Eier', '~Butter']);
    });

    test('adds them at once when its recordings are transcribed already', () {
      final voice = notes.capture('Sugar', recordings: [_recording(1)]);
      notes.setTranscript(voice.id, voice.recordings.single, 'Salt and tea');
      lists.addVoiceCapture(list, voice.id, _wall);
      expect(shown(), ['Flour', 'Sugar', 'Salt', 'tea']);
      expect(lists.owedTo(voice.id), isNull);
    });

    test('makes the lines of a text read out no Line, but adds the items '
        'said in each', () {
      final voice = notes.capture('Sugar', recordings: [_recording(1)]);
      notes.addRecording(voice.id, _recording(2));
      final [first, second] = notes.byId(voice.id)!.recordings;
      notes.setTranscript(voice.id, first, 'Salt and tea');
      notes.setTranscript(voice.id, second, 'Milk und Honey');
      lists.addVoiceCapture(list, voice.id, _wall);
      expect(shown(), ['Flour', 'Sugar', 'Salt', 'tea', 'Milk', 'Honey']);
      expect(lists.owedTo(voice.id), isNull);
      expect(
        notes.byId(voice.id)?.text,
        'Sugar\n\n${extracted('Salt and tea')}\n\n'
        '${extracted('Milk und Honey')}',
      );
    });

    test('adds the items said of a text read out at once, those of the '
        'other recording once it is transcribed', () {
      final voice = notes.capture('Bread', recordings: [_recording(1)]);
      notes.addRecording(voice.id, _recording(2));
      final [first, second] = notes.byId(voice.id)!.recordings;
      notes.setTranscript(voice.id, first, 'Salt and tea');
      lists.addVoiceCapture(list, voice.id, _wall);
      expect(shown(), ['Flour', 'Bread', 'Salt', 'tea']);
      expect(lists.owedTo(voice.id), list);
      notes.setTranscript(voice.id, second, 'Milk');
      lists.addOwedLines(voice.id, 'Milk', _wall);
      expect(shown(), ['Flour', 'Bread', 'Salt', 'tea', 'Milk']);
      expect(lists.owedTo(voice.id), isNull);
    });

    test('brings back the struck Lines its typed text and its text read '
        'out name', () {
      for (final text in ['Milk', 'Eggs']) {
        final line = lists.add(list, text, _wall);
        // A time set, as a new Line is Once (obf-1356).
        lists.setReappear(line, Reappear.after(1, ReappearUnit.week));
        lists.check(line, _wall);
      }
      expect(shown(), ['Flour', '~Milk', '~Eggs']);
      final voice = notes.capture('Milk', recordings: [_recording(1)]);
      notes.setTranscript(voice.id, voice.recordings.single, 'Eggs');
      lists.addVoiceCapture(list, voice.id, _wall);
      expect(shown(), ['Flour', 'Milk', 'Eggs']);
    });

    test('adds the items said beside a typed line holding them in part', () {
      final voice = notes.capture('Milchreis', recordings: [_recording(1)]);
      lists.addVoiceCapture(list, voice.id, _wall);
      notes.setTranscript(voice.id, voice.recordings.single, 'Milch');
      lists.addOwedLines(voice.id, 'Milch', _wall);
      expect(shown(), ['Flour', 'Milchreis', 'Milch']);
    });

    test('adds the items said of each recording as it is transcribed, and '
        'owes nothing once the last is', () {
      final voice = notes.capture('', recordings: [_recording(1)]);
      notes.addRecording(voice.id, _recording(2));
      final [first, second] = notes.byId(voice.id)!.recordings;
      lists.addVoiceCapture(list, voice.id, _wall);
      notes.setTranscript(voice.id, second, 'Tea');
      lists.addOwedLines(voice.id, 'Tea', _wall);
      expect(shown(), ['Flour', 'Tea']);
      expect(lists.owedTo(voice.id), list);
      notes.setTranscript(voice.id, first, 'Milk');
      lists.addOwedLines(voice.id, 'Milk', _wall);
      expect(shown(), ['Flour', 'Tea', 'Milk']);
      expect(lists.owedTo(voice.id), isNull);
    });

    test('goes where the list lies', () {
      final home = Places(store).addArea('Home');
      notes.file(list, home.id);
      final voice = notes.capture('', recordings: [_recording(1)]);
      lists.addVoiceCapture(list, voice.id, _wall);
      expect(notes.byId(voice.id)?.place, home.id);
    });

    test('owes nothing once the Merge is undone or the list is a plain '
        'Note', () {
      final voice = notes.capture('', recordings: [_recording(1)]);
      lists.addVoiceCapture(list, voice.id, _wall);
      notes.undoMerge(voice.id);
      notes.setTranscript(voice.id, voice.recordings.single, 'Tea');
      expect(lists.addOwedLines(voice.id, 'Tea', _wall), isEmpty);
      expect(lists.owedTo(voice.id), isNull);
      expect(shown(), ['Flour']);

      final other = notes.capture('', recordings: [_recording(2)]);
      lists.addVoiceCapture(list, other.id, _wall);
      lists.toPlain(list, _wall);
      notes.setTranscript(other.id, other.recordings.single, 'Tea');
      expect(lists.addOwedLines(other.id, 'Tea', _wall), isEmpty);
      expect(lists.owedTo(other.id), isNull);
    });

    test('is refused for a Note that is no Shopping List, writing '
        'nothing', () {
      final plain = notes.capture('Plain').id;
      final voice = notes.capture('', recordings: [_recording(1)]);
      final before = store.currentSeq();
      expect(
        () => lists.addVoiceCapture(plain, voice.id, _wall),
        throwsArgumentError,
      );
      expect(store.currentSeq(), before);
    });
  });
}
