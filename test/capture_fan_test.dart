import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations_de.dart';
import 'package:oldbrainfix/l10n/app_localizations_en.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/app_lock.dart';
import 'package:oldbrainfix/src/capture_requests.dart';
import 'package:oldbrainfix/src/capture_fan.dart';
import 'package:oldbrainfix/src/capture_screen.dart';
import 'package:oldbrainfix/src/dashboard_screen.dart';
import 'package:oldbrainfix/src/lock_screen.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/photo_platform.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_capture_requests.dart';
import 'fake_lock.dart';
import 'fake_photos.dart';
import 'fake_voice.dart';
import 'open_capture.dart';

final recorded = Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70]);

final en = AppLocalizationsEn();

void main() {
  late Store store;
  late Notes notes;
  late FakeCaptureRequests requests;
  late FakeVoice voice;
  late FakePhotos photos;

  setUp(() {
    store = Store.inMemory()..starterSetOffered = true;
    notes = Notes(store);
    requests = FakeCaptureRequests();
    voice = FakeVoice(nextRecording: recorded);
    photos = FakePhotos(nextPhoto: onePixelPng);
  });
  tearDown(() => store.close());

  /// The app; behind the App Lock when [locked], whose lock screen keeps
  /// the "+" and its fan (obf-1277).
  Future<void> start(WidgetTester tester, {bool locked = false}) async {
    if (locked) {
      store
        ..setPin('2468', iterations: 10)
        ..appLockOn = true;
    }
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        requests: requests,
        voice: voice,
        photos: photos,
        lock: FakeBiometrics(can: false),
      ),
    );
    await tester.pumpAndSettle();
  }

  final lockScreen = find.byType(LockScreen);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final plus = find.byIcon(Icons.add);
  final close = find.byKey(const ValueKey('captureFanClose'));
  const ways = ['text', 'voice', 'photo', 'gallery', 'paste'];

  void expectFanOpen(bool open) {
    for (final way in ways) {
      expect(fanEntry(way), open ? findsOneWidget : findsNothing);
    }
    expect(close, open ? findsOneWidget : findsNothing);
  }

  group('The Dashboard\'s Quick section (obf-1277)', () {
    testWidgets('shows only the ways the Device has, then Editor and '
        'Reminder', (tester) async {
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await showDashboard(tester);

      for (final way in ['text', 'editor', 'reminder']) {
        expect(quickButton(way), findsOneWidget, reason: way);
      }
      for (final way in ['voice', 'photo', 'gallery', 'paste']) {
        expect(quickButton(way), findsNothing, reason: way);
      }
      expect(plus, findsNothing);
    });

    testWidgets('has the ways in the order of the fan, then Editor and '
        'Reminder, and opens no capture by itself', (tester) async {
      await start(tester);
      await showDashboard(tester);
      final order = [...ways, 'editor', 'reminder'];
      final at = [for (final way in order) tester.getTopLeft(quickButton(way))];
      for (var i = 1; i < at.length; i++) {
        expect(
          at[i].dy > at[i - 1].dy ||
              (at[i].dy == at[i - 1].dy && at[i].dx > at[i - 1].dx),
          isTrue,
          reason: order[i],
        );
      }
      expect(find.byType(CaptureScreen), findsNothing);
      expect(voice.starts, 0);
      expect(photos.taken, 0);
      expect(photos.picks, 0);
      expect(photos.pastes, 0);
    });
  });

  group('"+" on the lock screen', () {
    testWidgets('fans out Text, Voice, Photo, Gallery and Paste, each with '
        'its words, and opens no capture by itself', (tester) async {
      await start(tester, locked: true);
      await tap(tester, plus);

      expectFanOpen(true);
      for (final label in ['Text', 'Voice', 'Photo', 'Gallery', 'Paste']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(fanEntry('editor'), findsNothing);
      expect(find.byType(CaptureScreen), findsNothing);
      // The fan opens upward from "+", Text nearest it.
      final closeTop = tester.getRect(close).top;
      final tops = [for (final way in ways) tester.getRect(fanEntry(way)).top];
      expect(tops.first, lessThan(closeTop));
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], lessThan(tops[i - 1]));
      }
      expect(voice.starts, 0);
      expect(photos.taken, 0);
      expect(photos.picks, 0);
      // The clipboard is read only once Paste is tapped.
      expect(photos.pastes, 0);
    });

    testWidgets('shows only the ways the Device has', (tester) async {
      store
        ..setPin('2468', iterations: 10)
        ..appLockOn = true;
      await tester.pumpWidget(
        OldBrainFixApp(store: store, lock: FakeBiometrics(can: false)),
      );
      await tester.pumpAndSettle();
      await tap(tester, plus);

      expect(fanEntry('text'), findsOneWidget);
      expect(fanEntry('editor'), findsNothing);
      expect(fanEntry('voice'), findsNothing);
      expect(fanEntry('photo'), findsNothing);
      expect(fanEntry('gallery'), findsNothing);
      expect(fanEntry('paste'), findsNothing);
    });

    testWidgets('speaks German', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await start(tester, locked: true);
      await tap(tester, plus);

      final de = AppLocalizationsDe();
      for (final label in [de.text, de.voice, de.photo, de.gallery, de.paste]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.byTooltip(de.captureFanClose), findsOneWidget);
    });
  });

  group('The fan closes', () {
    testWidgets('on a second tap of "+", which reads as close', (tester) async {
      await start(tester, locked: true);
      await tap(tester, plus);
      expect(
        find.descendant(of: close, matching: find.byIcon(Icons.close)),
        findsOneWidget,
      );

      await tap(tester, close);

      expectFanOpen(false);
      expect(find.byType(CaptureScreen), findsNothing);
      expect(notes.all(), isEmpty);
    });

    testWidgets('on a tap outside, which opens nothing under it', (
      tester,
    ) async {
      await start(tester, locked: true);
      await tap(tester, plus);

      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();

      expectFanOpen(false);
      expect(find.byType(CaptureScreen), findsNothing);
      expect(lockScreen, findsOneWidget);
    });

    testWidgets('on Back, staying on the lock screen', (tester) async {
      await start(tester, locked: true);
      await tap(tester, plus);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expectFanOpen(false);
      expect(lockScreen, findsOneWidget);
      // "+" opens it again.
      await tap(tester, plus);
      expectFanOpen(true);
    });

    testWidgets('when an entry point asks for Capture meanwhile, which '
        'opens directly', (tester) async {
      await start(tester, locked: true);
      await tap(tester, plus);

      requests.request(CaptureMode.voice);
      await tester.pumpAndSettle();

      expect(find.byType(CaptureScreen), findsOneWidget);
      expect(voice.starts, 1);
      expect(fanEntry('text'), findsNothing);
      await tap(tester, find.byKey(const ValueKey('stopRecording')));
      await saveCapture(tester);
      expectFanOpen(false);
      expect(lockScreen, findsOneWidget);
    });
  });

  // From the Dashboard's Quick section (obf-1277), as from the fan.
  group('Each way opens its capture', () {
    testWidgets('Text opens text Capture with the keyboard up', (tester) async {
      await start(tester);
      await openTextCapture(tester);

      expect(find.byType(CaptureScreen), findsOneWidget);
      expectFanOpen(false);
      expect(tester.widget<TextField>(find.byType(TextField)).autofocus, true);
      expect(voice.starts, 0);
      expect(photos.taken, 0);
      expect(photos.picks, 0);

      await tester.enterText(find.byType(TextField), 'call the vet');
      await saveCapture(tester);
      expect(notes.all().single.text, 'call the vet');
    });

    testWidgets('Voice starts recording at once', (tester) async {
      await start(tester);
      await openCaptureBy(tester, 'voice');

      expect(find.byType(CaptureScreen), findsOneWidget);
      expect(voice.starts, 1);
      expect(voice.recording, isTrue);

      await tap(tester, find.byKey(const ValueKey('stopRecording')));
      expect(notes.all().single.recordings, hasLength(1));
    });

    testWidgets('Photo opens the camera, then text Capture with the photo', (
      tester,
    ) async {
      await start(tester);
      await openCaptureBy(tester, 'photo');

      expect(photos.taken, 1);
      expect(find.byType(CaptureScreen), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).autofocus, false);
      expect(notes.all().single.photos, hasLength(1));
    });

    testWidgets('Gallery opens the picker and continues as a photo Note', (
      tester,
    ) async {
      photos.nextPicked = [onePixelPng, otherPng];
      await start(tester);
      await openCaptureBy(tester, 'gallery');

      expect(photos.picks, 1);
      expect(photos.taken, 0);
      expect(find.byType(CaptureScreen), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).autofocus, false);
      expect(notes.all().single.photos, hasLength(2));

      await tester.enterText(find.byType(TextField), 'the old flat');
      await saveCapture(tester);
      expect(notes.all().single.text, 'the old flat');
    });

    testWidgets('Gallery closed without picking leaves plain text Capture', (
      tester,
    ) async {
      await start(tester);
      await openCaptureBy(tester, 'gallery');

      expect(photos.picks, 1);
      expect(find.byType(CaptureScreen), findsOneWidget);
      expect(notes.all(), isEmpty);
      await saveCapture(tester);
      expect(notes.all(), isEmpty);
    });

    testWidgets('Paste fills text Capture with the clipboard\'s text', (
      tester,
    ) async {
      photos.clipboard = const SharedItem(text: 'call the vet');
      await start(tester);
      await openCaptureBy(tester, 'paste');

      expect(photos.pastes, 1);
      expect(find.byType(CaptureScreen), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.autofocus, isTrue);
      expect(field.controller!.text, 'call the vet');
      expect(field.controller!.selection.baseOffset, 'call the vet'.length);
      // Like typed text, it is written on leaving.
      expect(notes.all(), isEmpty);

      await saveCapture(tester);
      expect(notes.all().single.text, 'call the vet');
      expect(notes.all().single.photos, isEmpty);
    });

    testWidgets('Paste makes a picture the Note\'s photo, and text and '
        'picture one Note', (tester) async {
      photos.clipboard = SharedItem(
        text: 'the old flat',
        photos: [onePixelPng],
      );
      await start(tester);
      await openCaptureBy(tester, 'paste');

      final note = notes.all().single;
      expect(note.text, 'the old flat');
      expect(note.photos, hasLength(1));
      expect(photos.taken, 0);
      expect(photos.picks, 0);
    });

    testWidgets('Paste with Markdown on the clipboard makes a formatted '
        'Note', (tester) async {
      photos.clipboard = const SharedItem(text: '# Groceries\n- milk');
      await start(tester);
      await openCaptureBy(tester, 'paste');
      await saveCapture(tester);

      expect(notes.all().single.textFormat, TextFormats.markdown);
    });

    testWidgets('Paste with nothing usable opens text Capture empty and '
        'says so in the screen', (tester) async {
      await start(tester);
      await openCaptureBy(tester, 'paste');

      expect(photos.pastes, 1);
      expect(find.byType(CaptureScreen), findsOneWidget);
      expect(find.text(en.pasteEmpty), findsOneWidget);
      expect(notes.all(), isEmpty);

      // Typing answers it.
      await tester.enterText(find.byType(TextField), 'call');
      await tester.pump();
      expect(find.text(en.pasteEmpty), findsNothing);
      await saveCapture(tester);
      expect(notes.all().single.text, 'call');
    });
  });
  group('Editor (obf-1141), in the Quick section (obf-1277)', () {
    Finder noteText() => find.descendant(
      of: find.byKey(const ValueKey('note-text')),
      matching: find.byType(TextField),
    );

    testWidgets('opens an empty Note in the Note editor, typing; Back keeps '
        'it Unsorted with a Nudge in 1 h, on top of the Agenda', (
      tester,
    ) async {
      await start(tester);
      await openCaptureBy(tester, 'editor');

      expect(find.byType(NoteEditorScreen), findsOneWidget);
      expect(find.byType(CaptureScreen), findsNothing);
      expect(find.byKey(const ValueKey('editor-add-part')), findsNothing);
      final typing = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('note-text')),
          matching: find.byType(EditableText),
        ),
      );
      expect(typing.focusNode.hasFocus, isTrue);
      await tester.enterText(noteText(), 'call the vet');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(AgendaScreen).hitTestable(), findsOneWidget);
      final note = notes.all().single;
      expect(note.text, 'call the vet');
      expect(note.place, isNull);
      expect(note.nudge, isNotNull);
      expect(find.text('call the vet'), findsOneWidget);
    });

    testWidgets('left empty makes nothing, the Dashboard staying', (
      tester,
    ) async {
      await start(tester);
      await openCaptureBy(tester, 'editor');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(DashboardScreen).hitTestable(), findsOneWidget);
      expect(notes.all(), isEmpty);
    });

    testWidgets('is not in the lock screen\'s fan', (tester) async {
      final lock = AppLock(store: store);
      addTearDown(lock.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LockScope(
            lock: lock,
            child: LockScreen(lock: lock, onCapture: (_) {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, plus);
      expect(fanEntry('text'), findsOneWidget);
      expect(fanEntry('editor'), findsNothing);
    });
  });

  group('A long press on the lock screen\'s "+" (#282)', () {
    /// The hints a screen reader gives for the long press of [data].
    List<String?> longPressHints(SemanticsData data) => [
      for (final id in data.customSemanticsActionIds ?? const <int>[])
        if (CustomSemanticsAction.getAction(id) case final action?
            when action.action == SemanticsAction.longPress)
          action.hint,
    ];

    testWidgets('opens text Capture at once, with no fan', (tester) async {
      await start(tester, locked: true);
      await tester.longPress(plus);
      await tester.pumpAndSettle();

      expect(find.byType(CaptureScreen), findsOneWidget);
      expectFanOpen(false);
      expect(tester.widget<TextField>(find.byType(TextField)).autofocus, true);
      expect(voice.starts, 0);
      expect(photos.taken, 0);
      expect(photos.pastes, 0);

      await tester.enterText(find.byType(TextField), 'call the vet');
      await saveCapture(tester);
      expect(notes.all().single.text, 'call the vet');
      expect(lockScreen, findsOneWidget);
      // A tap still fans out.
      await tap(tester, plus);
      expectFanOpen(true);
    });

    testWidgets('is told to a screen reader with the button', (tester) async {
      final semantics = tester.ensureSemantics();
      await start(tester, locked: true);

      final data = tester.getSemantics(plus).getSemanticsData();
      expect(data.tooltip, en.captureTooltip);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(data.hasAction(SemanticsAction.longPress), isTrue);
      expect(longPressHints(data), [en.captureLongPressHint]);

      // The screen reader's long press opens it too.
      tester.semantics.longPress(
        find.semantics.byPredicate(
          (node) => node.getSemanticsData().tooltip == en.captureTooltip,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CaptureScreen), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('is an action of the button for VoiceOver on the iPhone', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await start(tester, locked: true);
        final data = tester.getSemantics(plus).getSemanticsData();
        final labels = [
          for (final id in data.customSemanticsActionIds ?? const <int>[])
            CustomSemanticsAction.getAction(id)?.label,
        ];
        expect(labels, contains(en.captureLongPressAction));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      semantics.dispose();
    });

    testWidgets('speaks German', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final semantics = tester.ensureSemantics();
      await start(tester, locked: true);

      final de = AppLocalizationsDe();
      final data = tester.getSemantics(plus).getSemanticsData();
      expect(data.tooltip, de.captureTooltip);
      expect(longPressHints(data), [de.captureLongPressHint]);
      semantics.dispose();
    });

    testWidgets('on the lock screen opens text Capture too', (tester) async {
      final lock = AppLock(store: store);
      addTearDown(lock.dispose);
      final picked = <CaptureWay>[];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LockScope(
            lock: lock,
            child: LockScreen(lock: lock, onCapture: picked.add),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.longPress(plus);
      await tester.pumpAndSettle();
      expect(picked, [CaptureWay.text]);
      expect(close, findsNothing);
      // A tap still fans out.
      await tap(tester, plus);
      expect(close, findsOneWidget);
    });
  });
}
