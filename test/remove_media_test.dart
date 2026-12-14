import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/browser.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/photo_views.dart';
import 'package:oldbrainfix/src/voice_platform.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'card_menu.dart';
import 'fake_photos.dart';
import 'reveal.dart';
import 'open_settings.dart';

final talk = Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 1]);
final hum = Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 2]);

/// [text] as a block read out of a file goes into a plain Note's text.
String block(String text) => ExtractedText.block(TextFormats.plain, text);

/// The text of [mixed]'s Note: its texts read out went into it.
final mixedText =
    'doctor\n\n${block('Room 12')}\n\n${block('Bring the insurance card')}';

void main() {
  late Store store;
  late Notes notes;
  var now = DateTime.utc(2026, 10, 24, 8);

  setUp(() {
    now = DateTime.utc(2026, 10, 24, 8);
    store = Store.inMemory(clock: () => now)..starterSetOffered = true;
    notes = Notes(store);
  });
  tearDown(() => store.close());

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        photos: FakePhotos(nextPhoto: onePixelPng),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Taps [finder] after scrolling it on screen: the card's ⋮ is longer
  /// than the test surface, and its menu scrolls.
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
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

  /// A Note with a photo whose Photo Text went into its text, one not
  /// read, a recording whose Transcript went into its text and one where
  /// no words were heard.
  Note mixed() {
    final captured = notes.capture(
      'doctor',
      photos: [onePixelPng, otherPng],
      recordings: [talk, hum],
    );
    final [spoken, silent] = captured.recordings;
    // The second photo is not read yet: no Photo Text at all.
    notes
      ..setPhotoText(captured.id, captured.photos.first, 'Room 12')
      ..setTranscript(captured.id, spoken, 'Bring the insurance card')
      ..setTranscript(captured.id, silent, '');
    return notes.byId(captured.id)!;
  }

  Finder inCard(Finder finder) =>
      find.descendant(of: find.byType(NoteCard), matching: finder);

  Finder inEditor(Finder finder) =>
      find.descendant(of: find.byType(NoteEditorScreen), matching: finder);

  /// Scrolls the editor back to its top, where the Note's text is.
  Future<void> top(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
    await tester.pumpAndSettle();
  }

  group('the card\'s ⋮', () {
    testWidgets('offers every photo and every recording', (tester) async {
      final note = mixed();
      await start(tester);
      await tap(tester, find.text('1 Unsorted'));
      await tap(tester, find.byKey(const ValueKey('note-menu')));
      await openCardGroup(tester, 'note-remove-');

      final [read, blank] = note.photos;
      final [spoken, silent] = note.recordings;
      // Read or not, with words or without (obf-1207, obf-1234).
      for (final hash in [read, blank, spoken, silent]) {
        expect(find.byKey(ValueKey('note-remove-$hash')), findsOneWidget);
      }
      expect(find.text('Remove photo'), findsNWidgets(2));
      expect(find.text('Remove recording'), findsNWidgets(2));
      // Their texts are in the Note's: no entry shows one.
      expect(
        find.descendant(
          of: find.byType(PopupMenuItem<VoidCallback>),
          matching: find.textContaining('Room 12'),
        ),
        findsNothing,
      );
    });

    testWidgets('removes only the photo after asking; its words stay in the '
        'Note\'s text, on the card and in the editor (obf-1234)', (
      tester,
    ) async {
      final note = mixed();
      final read = note.photos.first;
      await start(tester);
      await tap(tester, find.text('1 Unsorted'));
      expect(inCard(find.byType(NotePhoto)), findsNWidgets(2));
      await tap(tester, find.byKey(const ValueKey('note-menu')));
      await openCardGroup(tester, 'note-remove-');
      await tap(tester, find.byKey(ValueKey('note-remove-$read')));

      expect(find.text('Remove this photo?'), findsOneWidget);
      // Filled on the error colour, as every step that removes (obf-1081).
      final confirm = tester.widget<Material>(
        find.descendant(
          of: find.byKey(const ValueKey('remove-media-confirm')),
          matching: find.byType(Material),
        ),
      );
      final context = tester.element(find.byType(AlertDialog));
      expect(confirm.color, Theme.of(context).colorScheme.error);
      await tap(tester, find.text('Remove'));

      final after = notes.byId(note.id)!;
      expect(after.photos, [note.photos.last]);
      expect(after.text, mixedText);
      expect(inCard(find.byType(NotePhoto)), findsOneWidget);
      final text = inCard(find.textContaining('Room 12', findRichText: true));
      expect(text, findsOneWidget);

      // The card got shorter: its first line may sit above the screen.
      await reveal(tester, text);
      await tester.longPress(text);
      await tester.pumpAndSettle();
      expect(inEditor(find.byType(NotePhoto)), findsOneWidget);
      expect(inEditor(find.text(mixedText)), findsOneWidget);
    });

    testWidgets('search finds the Note by the words of a removed photo', (
      tester,
    ) async {
      final note = mixed();
      notes
        ..removePhoto(note.id, note.photos.first)
        ..capture('call the garage');
      await start(tester);
      await swipeToAreas(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(AreasScreen),
          matching: find.byType(TextField),
        ),
        'room 12',
      );
      await tester.pump(BrowserSearchField.pause);
      await tester.pumpAndSettle();

      expect(find.byType(NoteCard), findsOneWidget);
      // In the Note's text now, and among the places found (obf-1047).
      expect(
        inCard(find.textContaining('Room 12', findRichText: true)),
        findsWidgets,
      );
    });

    testWidgets('Cancel keeps the recording', (tester) async {
      final note = mixed();
      final spoken = note.recordings.first;
      await start(tester);
      await tap(tester, find.text('1 Unsorted'));
      await tap(tester, find.byKey(const ValueKey('note-menu')));
      await openCardGroup(tester, 'note-remove-');
      await tap(tester, find.byKey(ValueKey('note-remove-$spoken')));
      expect(find.text('Remove this recording?'), findsOneWidget);
      expect(
        find.text(
          'The recording goes from all your Devices and from everyone you '
          'share the Note\'s Area with.',
        ),
        findsOneWidget,
      );
      await tap(tester, find.text('Cancel'));

      expect(notes.byId(note.id)!.recordings, note.recordings);
      expect(inCard(find.byType(RecordingButton)), findsNWidgets(2));
      await tap(tester, find.byKey(const ValueKey('note-menu')));
      await openCardGroup(tester, 'note-remove-');
      expect(find.byKey(ValueKey('note-remove-$spoken')), findsOneWidget);
    });
  });

  group('the editor', () {
    testWidgets('has the button under every recording; removed, its '
        'Transcript stays in the text, which stays as it was', (tester) async {
      final note = mixed();
      final [spoken, silent] = note.recordings;
      await start(tester);
      await edit(tester, note.id);

      final button = find.byKey(ValueKey('remove:$spoken'));
      await reveal(tester, button);
      // It removes: filled on the error colour (obf-1107).
      expect(
        tester
            .widget<Material>(
              find
                  .descendant(of: button, matching: find.byType(Material))
                  .first,
            )
            .color,
        Theme.of(tester.element(button)).colorScheme.error,
      );
      expect(find.text('Remove recording'), findsWidgets);
      Finder recording(String hash) => find.byWidgetPredicate(
        (w) => w is RecordingButton && w.hash == hash,
        // Just above the button, maybe scrolled out of view.
        skipOffstage: false,
      );
      expect(recording(spoken), findsOneWidget);
      await tap(tester, button);
      await tap(tester, find.byKey(const ValueKey('remove-media-confirm')));

      final after = notes.byId(note.id)!;
      expect(after.text, mixedText);
      expect(after.recordings, [silent]);
      expect(after.removedRecordings, isEmpty);
      expect(recording(spoken), findsNothing);
      expect(
        find.byKey(ValueKey('remove:$spoken'), skipOffstage: false),
        findsNothing,
      );
      // The silent one keeps its own button (obf-1207).
      await top(tester);
      await reveal(tester, find.byKey(ValueKey('remove:$silent')));
      expect(find.byKey(ValueKey('remove:$silent')), findsOneWidget);
      await top(tester);
      expect(inEditor(find.text(mixedText)), findsOneWidget);

      // Leaving keeps the text as it was.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(note.id)!.text, mixedText);
      await tap(tester, find.text('1 Unsorted'));
      expect(inCard(find.byType(RecordingButton)), findsOneWidget);
      expect(
        inCard(find.textContaining('Bring the insurance', findRichText: true)),
        findsOneWidget,
      );
    });

    testWidgets('Cancel keeps the photo', (tester) async {
      final note = mixed();
      final read = note.photos.first;
      await start(tester);
      await edit(tester, note.id);
      await reveal(tester, find.byKey(ValueKey('remove:$read')));
      await tap(tester, find.byKey(ValueKey('remove:$read')));
      await tap(tester, find.text('Cancel'));

      expect(notes.byId(note.id)!.photos, note.photos);
      expect(find.byKey(ValueKey('remove:$read')), findsOneWidget);
    });

    testWidgets('a merged Note\'s photo goes from its Section; its words '
        'stay in the Section\'s text', (tester) async {
      final into = notes.capture('sauce');
      now = now.add(const Duration(minutes: 5));
      final merged = notes.capture('', photos: [onePixelPng]);
      final hash = merged.photos.single;
      notes
        ..setPhotoText(merged.id, hash, 'Tomatoes 400 g')
        ..merge(merged.id, into.id);
      await start(tester);
      await edit(tester, into.id);

      await reveal(tester, find.byKey(ValueKey('remove:$hash')));
      await tap(tester, find.byKey(ValueKey('remove:$hash')));
      await tap(tester, find.byKey(const ValueKey('remove-media-confirm')));

      final section = notes.sections(into.id).single;
      expect(section.photos, isEmpty);
      expect(section.text, block('Tomatoes 400 g'));
      expect(inEditor(find.byType(NotePhoto)), findsNothing);
      await tester.scrollUntilVisible(
        inEditor(find.text(block('Tomatoes 400 g'))),
        -100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(inEditor(find.text(block('Tomatoes 400 g'))), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.sections(into.id).single.text, block('Tomatoes 400 g'));
      expect(notes.byId(into.id)!.text, 'sauce');
    });

    testWidgets('German fits on a narrow phone', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final note = mixed();
      final [read, _] = note.photos;
      await start(tester);
      await edit(tester, note.id);

      await reveal(tester, find.byKey(ValueKey('remove:$read')));
      expect(find.text('Foto entfernen'), findsWidgets);
      await tap(tester, find.byKey(ValueKey('remove:$read')));
      expect(find.text('Dieses Foto entfernen?'), findsOneWidget);
      expect(find.text('Entfernen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Abbrechen'));

      final spoken = note.recordings.first;
      await reveal(tester, find.byKey(ValueKey('remove:$spoken')));
      expect(find.text('Aufnahme entfernen'), findsWidgets);
      await tap(tester, find.byKey(ValueKey('remove:$spoken')));
      expect(find.text('Diese Aufnahme entfernen?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Abbrechen'));

      // The card's ⋮ holds both.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, find.text('1 unsortiert'));
      await tap(tester, find.byKey(const ValueKey('note-menu')));
      await openCardGroup(tester, 'note-remove-');
      await reveal(tester, find.byKey(ValueKey('note-remove-$spoken')));
      expect(find.text('Foto entfernen'), findsNWidgets(2));
      expect(find.text('Aufnahme entfernen'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  });
}
