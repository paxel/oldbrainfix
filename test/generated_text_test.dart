import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/speech_platform.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_ocr.dart';
import 'fake_photos.dart';
import 'fake_speech.dart';
import 'reveal.dart';

final talk = Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 1]);
final hum = Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 2]);
final mumble = Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 3]);

/// [text] as a block read out of a file goes into a plain Note's text.
String block(String text) => ExtractedText.block(TextFormats.plain, text);

void main() {
  late Store store;
  late Notes notes;
  late FakeSpeech speech;
  late FakeOcr ocr;

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 10, 28, 8))
      ..starterSetOffered = true;
    notes = Notes(store);
    speech = FakeSpeech(installed: WhisperModel.base.sha256);
    ocr = FakeOcr();
  });
  tearDown(() => store.close());

  Future<void> start(WidgetTester tester) async {
    // Tall enough that the editor builds all of a Note at once, so what
    // is not found is not there.
    tester.view
      ..physicalSize = const Size(1080, 9000)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        photos: FakePhotos(nextPhoto: onePixelPng),
        speech: speech,
        ocr: ocr,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Scrolls the editor back to its top, then down to [finder]: a
  /// change may have moved it above the screen.
  Future<void> seek(WidgetTester tester, Finder finder) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
    await tester.pumpAndSettle();
    await reveal(tester, finder);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await seek(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Opens the editor of the Note [id] from the Agenda.
  Future<void> edit(WidgetTester tester, String id) async {
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, Places(store), notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// A Note with [text], a photo whose Photo Text went into its text, a
  /// recording whose Transcript did, and one where no words were heard.
  Note mixed([String text = 'doctor']) {
    final captured = notes.capture(
      text,
      photos: [onePixelPng],
      recordings: [talk, hum],
    );
    final [spoken, silent] = captured.recordings;
    notes
      ..setPhotoText(captured.id, captured.photos.single, 'Room 12')
      ..setTranscript(captured.id, spoken, 'Bring the insurance card')
      ..setTranscript(captured.id, silent, '');
    return notes.byId(captured.id)!;
  }

  Finder key(String name, String hash) => find.byKey(ValueKey('$name:$hash'));

  /// The Note's text field as it shows, scrolled back into view.
  Future<String> field(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
    await tester.pumpAndSettle();
    return tester
        .widget<TextField>(find.byType(TextField).first)
        .controller!
        .text;
  }

  group('in the Note editor', () {
    testWidgets('the texts read out are in the Note\'s text, none beside '
        'its files (obf-1234)', (tester) async {
      final note = mixed();
      await start(tester);
      await edit(tester, note.id);
      expect(
        await field(tester),
        'doctor\n\n${block('Room 12')}\n\n'
        '${block('Bring the insurance card')}',
      );
      for (final hash in [...note.photos, ...note.recordings]) {
        for (final name in ['replace-text', 'append-text', 'remove-text']) {
          expect(key(name, hash), findsNothing, reason: name);
        }
      }
      expect(find.text('No words heard.'), findsNothing);
    });

    testWidgets('the actions stand side by side as outlined buttons, '
        'Remove filled on the error colour (obf-1107)', (tester) async {
      final note = mixed();
      final spoken = note.recordings.first;
      await start(tester);
      await edit(tester, note.id);
      await seek(tester, key('remove', spoken));
      expect(tester.widget(key('again', spoken)), isA<OutlinedButton>());
      final remove = key('remove', spoken);
      expect(
        tester
            .widget<Material>(
              find
                  .descendant(of: remove, matching: find.byType(Material))
                  .first,
            )
            .color,
        Theme.of(tester.element(remove)).colorScheme.error,
      );
      // Side by side where they fit, wrapping: one Wrap holds them both.
      final row = find.ancestor(of: remove, matching: find.byType(Wrap));
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: key('again', spoken)),
        findsOneWidget,
      );
    });

    testWidgets('Transcribe again appends one more block, the earlier one '
        'staying as edited; the field shows it and leaving keeps it', (
      tester,
    ) async {
      final note = mixed('');
      final spoken = note.recordings.first;
      speech.transcripts[1] = 'Bring the card';
      await start(tester);
      expect(speech.transcribed, isEmpty, reason: 'not on its own');
      await edit(tester, note.id);
      await tester.enterText(find.byType(TextField).first, 'Card please');
      await tap(tester, key('again', spoken));

      expect(speech.transcribed, [talk]);
      final both = 'Card please\n\n${block('Bring the card')}';
      expect(notes.byId(note.id)!.text, both);
      expect(await field(tester), both);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(note.id)!.text, both);
    });

    testWidgets('Transcribe again shows it is running meanwhile', (
      tester,
    ) async {
      final note = mixed();
      final spoken = note.recordings.first;
      speech
        ..transcripts[1] = 'Bring the card'
        ..transcribeGate = Completer<void>();
      await start(tester);
      await edit(tester, note.id);
      // The button spins meanwhile: nothing settles.
      await seek(tester, key('again', spoken));
      await tester.tap(key('again', spoken));
      await tester.pump();
      await tester.pump();
      expect(find.text('Transcribing…'), findsOneWidget);
      expect(
        tester.widget<OutlinedButton>(key('again', spoken)).onPressed,
        isNull,
      );

      speech.transcribeGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Transcribing…'), findsNothing);
      expect(
        notes.byId(note.id)!.text,
        endsWith(
          '${block('Bring the insurance card')}\n\n'
          '${block('Bring the card')}',
        ),
      );
    });

    testWidgets('Transcribe again tries a recording that failed before', (
      tester,
    ) async {
      final note = notes.capture('call', recordings: [mumble]);
      final hash = note.recordings.single;
      await start(tester);
      expect(speech.transcribed, [mumble]);
      expect(notes.byId(note.id)!.text, 'call');

      speech.transcripts[3] = 'Call Ann';
      await edit(tester, note.id);
      await tap(tester, key('again', hash));
      expect(speech.transcribed, [mumble, mumble]);
      expect(notes.byId(note.id)!.text, 'call\n\n${block('Call Ann')}');
    });

    testWidgets('a failed Transcribe again is announced at the top', (
      tester,
    ) async {
      final note = mixed();
      speech.transcripts.remove(1);
      await start(tester);
      await edit(tester, note.id);
      await tap(tester, key('again', note.recordings.first));

      expect(find.text('A recording could not be transcribed.'), findsOne);
      expect(notes.byId(note.id)!.text, note.text);
      await tester.tap(find.text('A recording could not be transcribed.'));
      await tester.pumpAndSettle();
      expect(find.text('Recording not transcribed'), findsOneWidget);
    });

    testWidgets('no Transcribe again without a speech model', (tester) async {
      speech.installed = null;
      final note = mixed();
      await start(tester);
      await edit(tester, note.id);
      await seek(tester, key('again', note.photos.single));
      await seek(tester, key('remove', note.recordings.first));
      expect(key('again', note.recordings.first), findsNothing);
    });

    testWidgets('no Transcribe again into a text in an unknown format', (
      tester,
    ) async {
      final note = mixed();
      store.append(
        note.id,
        NoteKeys.text,
        '{"format":"x-future","text":"# Shopping"}',
      );
      await start(tester);
      await edit(tester, note.id);
      await seek(tester, key('remove', note.recordings.first));
      expect(key('again', note.recordings.first), findsNothing);
      expect(key('again', note.photos.single), findsNothing);
    });

    testWidgets('Read the text again appends the Photo Text once more', (
      tester,
    ) async {
      final note = mixed();
      final photo = note.photos.single;
      ocr.texts[onePixelPng.length] = 'Room 14';
      await start(tester);
      expect(ocr.readPhotos, isEmpty, reason: 'not on its own');
      await edit(tester, note.id);
      await tap(tester, key('again', photo));

      final text = '${note.text}\n\n${block('Room 14')}';
      expect(notes.byId(note.id)!.text, text);
      expect(await field(tester), text);
    });

    testWidgets('removing a recording removes only the file; its Transcript '
        'stays in the text (obf-1234)', (tester) async {
      final note = mixed();
      final spoken = note.recordings.first;
      await start(tester);
      await edit(tester, note.id);
      await tap(tester, key('remove', spoken));
      expect(find.text('Remove this recording?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('remove-media-confirm')));
      await tester.pumpAndSettle();

      final after = notes.byId(note.id)!;
      expect(after.recordings, isNot(contains(spoken)));
      expect(after.text, note.text);
      expect(key('again', spoken), findsNothing);
      expect(await field(tester), note.text);
    });

    testWidgets('a Transcript read out while the editor is open goes after '
        'what was typed, and leaving keeps both (obf-1234)', (tester) async {
      // Nothing is transcribed on its own: the test reads it out.
      speech.installed = null;
      final note = notes.capture('doctor', recordings: [talk]);
      await start(tester);
      await edit(tester, note.id);
      await tester.enterText(find.byType(TextField).first, 'doctor at 9');
      await tester.pump();
      notes.setTranscript(note.id, note.recordings.single, 'Bring the card');
      await tester.pumpAndSettle();

      final both = 'doctor at 9\n\n${block('Bring the card')}';
      expect(await field(tester), both);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(note.id)!.text, both);
    });

    testWidgets('a Photo Text read out while nothing was typed shows in the '
        'field, and leaving writes nothing more', (tester) async {
      final note = notes.capture('doctor', photos: [onePixelPng]);
      ocr.readGate = Completer<void>();
      ocr.texts[onePixelPng.length] = 'Room 12';
      await start(tester);
      await edit(tester, note.id);
      ocr.readGate!.complete();
      await tester.pumpAndSettle();

      final text = 'doctor\n\n${block('Room 12')}';
      expect(notes.byId(note.id)!.text, text);
      expect(await field(tester), text);
      final entries = store.history(note.id).length;
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(note.id)!.text, text);
      expect(store.history(note.id).length, entries);
    });
  });

  testWidgets('texts an earlier version kept beside a photo or a removed '
      'recording go into the Note\'s text at the start (obf-1234)', (
    tester,
  ) async {
    speech.installed = null;
    final note = notes.capture(
      'doctor',
      photos: [onePixelPng],
      recordings: [talk],
    );
    final recording = note.recordings.single;
    // As a version before obf-1234 wrote them.
    store
      ..append(note.id, NoteKeys.ocr(note.photos.single), 'Room 12')
      ..append(note.id, NoteKeys.transcript(recording), 'Bring the card')
      ..append(note.id, NoteKeys.audio(recording), null);
    await start(tester);

    final after = notes.byId(note.id)!;
    expect(
      after.text,
      'doctor\n\n${block('Room 12')}\n\n${block('Bring the card')}',
    );
    expect(after.photoTexts, isEmpty);
    expect(after.transcripts, isEmpty);
    expect(after.removedRecordings, isEmpty);
    expect(ocr.readPhotos, isEmpty, reason: 'read before');
  });

  group('in a Section', () {
    /// "doctor" merged into "Health": its texts show in a Section.
    Future<(Note, String)> merged(WidgetTester tester, [Note? note]) async {
      note ??= mixed();
      final into = notes.capture('Health');
      notes.merge(note.id, into.id);
      await start(tester);
      await edit(tester, into.id);
      return (note, into.id);
    }

    testWidgets('Transcribe again appends to the Section\'s text', (
      tester,
    ) async {
      final (note, into) = await merged(tester);
      final spoken = note.recordings.first;
      speech.transcripts[1] = 'Bring the card';
      await tap(tester, key('again', spoken));
      expect(
        notes.byId(note.id)!.text,
        '${note.text}\n\n${block('Bring the card')}',
      );
      expect(notes.byId(into)!.text, 'Health');
      expect(await field(tester), 'Health');
    });

    testWidgets('a Transcript read out while the Section\'s field is open '
        'goes after what was typed there, and leaving keeps both', (
      tester,
    ) async {
      speech.installed = null;
      final (note, _) = await merged(
        tester,
        notes.capture('doctor', recordings: [talk]),
      );
      final section = find.byKey(ValueKey('section-text:${note.id}'));
      await seek(tester, section);
      await tester.enterText(
        find.descendant(of: section, matching: find.byType(EditableText)),
        'doctor at 9',
      );
      await tester.pump();
      notes.setTranscript(note.id, note.recordings.single, 'Bring the card');
      await tester.pumpAndSettle();

      final both = 'doctor at 9\n\n${block('Bring the card')}';
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: section, matching: find.byType(EditableText)),
            )
            .controller
            .text,
        both,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(note.id)!.text, both);
    });
  });
}
