import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/browser.dart';
import 'package:oldbrainfix/src/capture_screen.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/starter_set_screen.dart';
import 'package:oldbrainfix/src/sync_line.dart';
import 'package:oldbrainfix/src/speech_model_screen.dart';
import 'package:oldbrainfix/src/speech_offer_screen.dart';
import 'package:oldbrainfix/src/running.dart';
import 'package:oldbrainfix/src/speech_platform.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_speech.dart';
import 'fake_voice.dart';
import 'open_settings.dart';
import 'open_capture.dart';

/// Stand-ins for two recordings, told apart by their last byte.
final first = Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 1]);
final second = Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70, 2]);

const wrongHash =
    '0000000000000000000000000000000000000000000000000000000000000000';

/// What a speech model not kept is announced as.
const notKept = 'The speech model was not kept.';

/// [text] as a Transcript goes into a plain Note's text (obf-1234).
String block(String text) => ExtractedText.block(TextFormats.plain, text);

/// Why and what to do when the download broke off.
const brokeOff =
    'The download did not finish. Nothing was kept; try again later.';

/// Why and what to do when the model is not a pinned one.
const notPinned =
    'That is not the expected speech model. Download one of the models '
    'listed, or pick the file of one of them.';

/// Taps the speech model announced as not kept and expects its failure
/// dialog to say [why], with Report; closes it.
Future<void> expectNotKept(WidgetTester tester, String why) async {
  await tester.tap(find.text(notKept));
  await tester.pumpAndSettle();
  expect(find.text('Speech model not kept'), findsOneWidget);
  expect(find.text(why), findsOneWidget);
  expect(find.text('Report'), findsOneWidget);
  await tester.tap(find.text('Close'));
  await tester.pumpAndSettle();
}

void main() {
  late Store store;
  late Notes notes;
  late FakeSpeech speech;
  late FakeVoice voice;
  var now = DateTime.utc(2026, 10, 24, 8);

  setUp(() {
    now = DateTime.utc(2026, 10, 24, 8);
    store = Store.inMemory(clock: () => now)..starterSetOffered = true;
    notes = Notes(store);
    speech = FakeSpeech();
    voice = FakeVoice(nextRecording: first);
  });
  tearDown(() => store.close());

  Future<void> start(WidgetTester tester, {SpeechPlatform? platform}) async {
    await tester.pumpWidget(
      OldBrainFixApp(store: store, voice: voice, speech: platform ?? speech),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Taps [finder] while a progress bar may run, which never settles.
  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pump();
    await tester.pump();
  }

  final modelButton = find.text('Speech model');

  /// Opens the speech model page from Settings.
  Future<void> openModel(WidgetTester tester) async {
    await openSettingsPage(tester, SettingsPage.capture);
    await tester.ensureVisible(modelButton);
    await tap(tester, modelButton);
    expect(find.byType(SpeechModelScreen), findsOneWidget);
  }

  final download = find.text('Download (148 MB)');
  final base = find.byKey(const ValueKey('speech-model-base'));
  final small = find.byKey(const ValueKey('speech-model-small'));
  final missing = find.text('No speech model yet');

  /// Chooses the model option [finder] on the speech model page, which
  /// starts its download.
  Future<void> choose(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await press(tester, finder);
  }

  /// Whether the option [finder] is the chosen one.
  bool chosen(WidgetTester tester, Finder finder) =>
      tester
          .widget<RadioGroup<WhisperModel?>>(
            find.byType(RadioGroup<WhisperModel?>),
          )
          .groupValue ==
      tester.widget<RadioListTile<WhisperModel?>>(finder).value;
  final pick = find.text('Use a file of my own');
  final ready = find.text(
    'The speech model is ready. Voice Notes are transcribed on this phone.',
  );

  group('the speech model page', () {
    testWidgets('is in Settings where there is a speech layer', (tester) async {
      await start(tester, platform: const NoSpeech());
      await openSettingsPage(tester, SettingsPage.capture);
      expect(modelButton, findsNothing);
    });

    testWidgets('tells the sizes, where the models come from and whose they '
        'are', (tester) async {
      await start(tester);
      await openModel(tester);
      expect(find.text('Base, 148 MB'), findsOneWidget);
      expect(
        find.text('Faster, and enough for English or German alone.'),
        findsOneWidget,
      );
      expect(find.text('Small, 488 MB'), findsOneWidget);
      expect(
        find.text(
          'Better with English words in German speech, but slower, '
          'and it needs more memory.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Only the chosen model is kept'),
        findsOneWidget,
      );
      expect(find.textContaining('ggml-base.bin or ggml-small.bin'), findsOne);
      // None chosen while there is none.
      expect(chosen(tester, base), isFalse);
      expect(chosen(tester, small), isFalse);
      expect(
        find.textContaining('only from Old Brain Fix\'s own release on GitHub'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Whisper by OpenAI, Copyright (c) 2022 OpenAI'),
        findsOneWidget,
      );
      expect(missing, findsOneWidget);
      expect(pick, findsOneWidget);
      // Nothing is fetched without asking.
      expect(speech.downloads, isEmpty);
    });

    testWidgets('downloads from the project\'s release with progress', (
      tester,
    ) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, base);

      expect(speech.downloads, [WhisperModel.base.url]);
      expect(
        WhisperModel.base.url.toString(),
        'https://github.com/paxel/oldbrainfix/releases/download/'
        'whisper-model-v1/ggml-base.bin',
      );
      speech.report(50 * 1000 * 1000, 147951465);
      await tester.pump();
      expect(find.text('Downloading: 50 of 148 MB'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, closeTo(50e6 / 147951465, 1e-9));

      speech.bring(WhisperModel.base.sha256);
      await tester.pumpAndSettle();
      expect(ready, findsOneWidget);
      expect(speech.installed, WhisperModel.base.sha256);
    });

    testWidgets('a download with the wrong checksum is rejected', (
      tester,
    ) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, base);
      speech.bring(wrongHash);
      await tester.pumpAndSettle();

      await expectNotKept(tester, notPinned);
      expect(speech.installed, isNull);
      expect(speech.side, isNull);
      // Once at the start, once for the wrong model.
      expect(speech.discards, 2);
      expect(missing, findsOneWidget);
    });

    testWidgets('a download that breaks off says so and keeps nothing', (
      tester,
    ) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, base);
      speech.bring(null);
      await tester.pumpAndSettle();

      await expectNotKept(tester, brokeOff);
      expect(speech.installed, isNull);
      expect(missing, findsOneWidget);
    });

    testWidgets('a cancelled download keeps nothing and says nothing', (
      tester,
    ) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, base);
      await press(tester, find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(speech.cancels, 1);
      expect(speech.installed, isNull);
      expect(find.text(notKept), findsNothing);
      expect(missing, findsOneWidget);
    });

    testWidgets('a picked file is kept when it is the pinned model', (
      tester,
    ) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, pick);
      expect(speech.picks, 1);
      speech.bring(WhisperModel.base.sha256);
      await tester.pumpAndSettle();

      expect(ready, findsOneWidget);
      expect(speech.installed, WhisperModel.base.sha256);
      expect(speech.downloads, isEmpty);
    });

    testWidgets('a picked file that is not the pinned model is rejected', (
      tester,
    ) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, pick);
      speech.bring(wrongHash);
      await tester.pumpAndSettle();

      await expectNotKept(tester, notPinned);
      expect(speech.installed, isNull);
    });

    testWidgets('picking no file changes nothing', (tester) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, pick);
      speech.bring(null);
      await tester.pumpAndSettle();

      expect(find.text(notKept), findsNothing);
      expect(pick, findsOneWidget);
    });

    testWidgets('a model in place that is not the pinned one is dropped', (
      tester,
    ) async {
      speech.installed = wrongHash;
      notes.capture('', recordings: [first]);
      speech.transcripts[1] = 'never';
      await start(tester);

      expect(speech.removes, 1);
      expect(speech.transcribed, isEmpty);
      await openModel(tester);
      expect(missing, findsOneWidget);
    });

    testWidgets('a fetch cut off when the app was closed is dropped', (
      tester,
    ) async {
      speech.side = WhisperModel.base.sha256;
      await start(tester);
      expect(speech.side, isNull);
      expect(speech.installed, isNull);
    });

    testWidgets('says so where Whisper does not run', (tester) async {
      speech.runs = false;
      await start(tester);
      await openModel(tester);
      expect(
        find.text(
          'Transcripts are not available on this device. '
          'Voice recordings are kept as they are.',
        ),
        findsOneWidget,
      );
      expect(base, findsNothing);
    });
    testWidgets('choosing small downloads it and switches to it; the base '
        'model stays in use until small is in place', (tester) async {
      speech.installed = WhisperModel.base.sha256;
      notes.capture('', recordings: [first]);
      speech.transcripts[1] = 'before';
      await start(tester);
      await openModel(tester);
      expect(ready, findsOneWidget);
      expect(chosen(tester, base), isTrue);

      await choose(tester, small);
      expect(speech.downloads, [WhisperModel.small.url]);
      expect(
        WhisperModel.small.url.toString(),
        'https://github.com/paxel/oldbrainfix/releases/download/'
        'whisper-model-v1/ggml-small.bin',
      );
      expect(chosen(tester, small), isTrue);
      // Still transcribing with base meanwhile.
      notes.capture('', recordings: [second]);
      speech.transcripts[2] = 'meanwhile';
      await tester.pump();
      await tester.pump();
      expect(speech.transcribed, [first, second]);
      expect(speech.installed, WhisperModel.base.sha256);

      speech.bring(WhisperModel.small.sha256);
      await tester.pumpAndSettle();
      expect(ready, findsOneWidget);
      // The new one took the old one's place: only small is kept.
      expect(speech.installed, WhisperModel.small.sha256);
      expect(speech.side, isNull);
      expect(chosen(tester, small), isTrue);
      final model = SpeechScope.of(
        tester.element(find.byType(SpeechModelScreen)),
      )!.model;
      expect(model.current, WhisperModel.small);

      // And back to base the same way.
      await choose(tester, base);
      expect(speech.downloads.last, WhisperModel.base.url);
      speech.bring(WhisperModel.base.sha256);
      await tester.pumpAndSettle();
      expect(speech.installed, WhisperModel.base.sha256);
      expect(chosen(tester, base), isTrue);
    });

    testWidgets('a switch that breaks off keeps the model in use', (
      tester,
    ) async {
      speech.installed = WhisperModel.base.sha256;
      await start(tester);
      await openModel(tester);
      await choose(tester, small);
      speech.bring(null);
      await tester.pumpAndSettle();

      await expectNotKept(tester, brokeOff);
      expect(speech.installed, WhisperModel.base.sha256);
      expect(ready, findsOneWidget);
      expect(chosen(tester, base), isTrue);
    });

    testWidgets('a cancelled switch keeps the model in use', (tester) async {
      speech.installed = WhisperModel.base.sha256;
      await start(tester);
      await openModel(tester);
      await choose(tester, small);
      await tester.ensureVisible(find.text('Cancel'));
      await press(tester, find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(speech.cancels, 1);
      expect(speech.installed, WhisperModel.base.sha256);
      expect(chosen(tester, base), isTrue);
    });

    testWidgets('a download of small that brings base is not kept', (
      tester,
    ) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, small);
      speech.bring(WhisperModel.base.sha256);
      await tester.pumpAndSettle();

      await expectNotKept(tester, notPinned);
      expect(speech.installed, isNull);
      expect(missing, findsOneWidget);
    });

    testWidgets('a picked file is kept as small when it is small', (
      tester,
    ) async {
      speech.installed = WhisperModel.base.sha256;
      await start(tester);
      await openModel(tester);
      await choose(tester, pick);
      speech.bring(WhisperModel.small.sha256);
      await tester.pumpAndSettle();

      expect(ready, findsOneWidget);
      expect(speech.installed, WhisperModel.small.sha256);
      expect(chosen(tester, small), isTrue);
      expect(speech.downloads, isEmpty);
    });

    testWidgets('small in place is kept at the next start', (tester) async {
      speech.installed = WhisperModel.small.sha256;
      notes.capture('', recordings: [first]);
      speech.transcripts[1] = 'with small';
      await start(tester);

      expect(speech.removes, 0);
      expect(speech.transcribed, [first]);
      await openModel(tester);
      expect(ready, findsOneWidget);
      expect(chosen(tester, small), isTrue);
    });

    testWidgets('the German page fits the phone', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      speech.installed = WhisperModel.base.sha256;
      await start(tester);
      await openSettingsPage(tester, SettingsPage.capture);
      await tester.ensureVisible(find.text('Sprachmodell'));
      await tap(tester, find.text('Sprachmodell'));
      expect(find.byType(SpeechModelScreen), findsOneWidget);

      expect(find.text('Basis, 148 MB'), findsOneWidget);
      expect(find.text('Klein, 488 MB'), findsOneWidget);
      await tester.ensureVisible(find.text('Eigene Datei verwenden'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('ggml-base.bin oder ggml-small.bin'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('the first-start offer', () {
    final notNow = find.text('Not now');
    final mobileHint = find.byKey(const ValueKey('speech-offer-mobile-data'));

    /// A first start up to the Starter Set's Start.
    Future<void> firstStart(
      WidgetTester tester, {
      SpeechPlatform? platform,
    }) async {
      store.starterSetOffered = false;
      await start(tester, platform: platform);
      await tap(tester, find.byKey(const ValueKey('first-new')));
      expect(find.byType(StarterSetScreen), findsOneWidget);
      expect(find.byType(SpeechOfferScreen), findsNothing);
      await tap(tester, find.text('Start'));
    }

    testWidgets('comes after the Starter Set; Not now goes on without the '
        'model, which Settings still offers', (tester) async {
      await firstStart(tester);
      expect(find.byType(SpeechOfferScreen), findsOneWidget);
      expect(find.text('Transcribe voice Notes on the phone?'), findsOneWidget);
      expect(find.textContaining('speech model (148 MB)'), findsOneWidget);
      expect(mobileHint, findsNothing);

      await tap(tester, notNow);
      expect(find.byType(SpeechOfferScreen), findsNothing);
      expect(find.byType(AgendaScreen), findsOneWidget);
      expect(speech.downloads, isEmpty);

      await openModel(tester);
      expect(base, findsOneWidget);
      expect(pick, findsOneWidget);
    });

    testWidgets('Download starts the download in the background and the '
        'setup goes on at once', (tester) async {
      await firstStart(tester);
      await tap(tester, download);

      expect(speech.downloads, [WhisperModel.base.url]);
      expect(find.byType(SpeechOfferScreen), findsNothing);
      expect(find.byType(AgendaScreen), findsOneWidget);
      expect(
        SpeechScope.of(tester.element(find.byType(AgendaScreen)))!.model.status,
        ModelStatus.fetching,
      );

      speech.bring(WhisperModel.base.sha256);
      await tester.pumpAndSettle();
      expect(speech.installed, WhisperModel.base.sha256);
    });

    testWidgets('a background download that breaks off is announced', (
      tester,
    ) async {
      await firstStart(tester);
      await tap(tester, download);

      speech.bring(null);
      await tester.pumpAndSettle();
      await expectNotKept(tester, brokeOff);
    });

    testWidgets('says so beside the button on mobile data', (tester) async {
      speech.mobileData = true;
      await firstStart(tester);
      expect(mobileHint, findsOneWidget);
      expect(
        find.text('You are on mobile data. The download uses 148 MB of it.'),
        findsOneWidget,
      );
    });

    testWidgets('is not shown on a phone that finished setup', (tester) async {
      await start(tester);
      expect(find.byType(SpeechOfferScreen), findsNothing);
      expect(find.byType(AgendaScreen), findsOneWidget);
    });

    testWidgets('is not shown where Whisper does not run', (tester) async {
      await firstStart(tester, platform: FakeSpeech(runs: false));
      expect(find.byType(SpeechOfferScreen), findsNothing);
      expect(find.byType(AgendaScreen), findsOneWidget);
    });

    testWidgets('is not shown where a model is in place', (tester) async {
      await firstStart(
        tester,
        platform: FakeSpeech(installed: WhisperModel.base.sha256),
      );
      expect(find.byType(SpeechOfferScreen), findsNothing);
      expect(find.byType(AgendaScreen), findsOneWidget);
    });

    testWidgets('is not shown without a speech layer', (tester) async {
      await firstStart(tester, platform: const NoSpeech());
      expect(find.byType(SpeechOfferScreen), findsNothing);
      expect(find.byType(AgendaScreen), findsOneWidget);
    });
  });

  group('the model a Backup carries (obf-1098)', () {
    const downloaded = (name: 'base', source: SpeechModelSource.download);
    const fromFile = (name: 'base', source: SpeechModelSource.file);

    testWidgets('a download is noted as downloaded, a picked file as taken '
        'from a file', (tester) async {
      await start(tester);
      expect(store.speechModelChoice, isNull);
      await openModel(tester);
      await choose(tester, small);
      speech.bring(WhisperModel.small.sha256);
      await tester.pumpAndSettle();
      expect(store.speechModelChoice, (
        name: 'small',
        source: SpeechModelSource.download,
      ));

      await choose(tester, pick);
      speech.bring(WhisperModel.base.sha256);
      await tester.pumpAndSettle();
      expect(store.speechModelChoice, fromFile);
    });

    testWidgets('a fetch that is not kept leaves the choice as it was', (
      tester,
    ) async {
      speech.installed = WhisperModel.base.sha256;
      await start(tester);
      expect(store.speechModelChoice, downloaded);
      await openModel(tester);
      await choose(tester, small);
      speech.bring(null);
      await tester.pumpAndSettle();
      await choose(tester, pick);
      speech.bring(wrongHash);
      await tester.pumpAndSettle();
      expect(store.speechModelChoice, downloaded);
    });

    testWidgets('a model in place from before is noted as downloaded; a '
        'noted file stays one', (tester) async {
      speech.installed = WhisperModel.base.sha256;
      await start(tester);
      expect(store.speechModelChoice, downloaded);

      // The next start: the app anew.
      store.speechModelChoice = fromFile;
      await tester.pumpWidget(const SizedBox());
      await start(tester, platform: FakeSpeech(installed: speech.installed));
      expect(store.speechModelChoice, fromFile);
    });

    testWidgets('a model that is dropped or gone is noted as none', (
      tester,
    ) async {
      store.speechModelChoice = downloaded;
      speech.installed = wrongHash;
      await start(tester);
      expect(speech.removes, 1);
      expect(store.speechModelChoice, isNull);
    });

    group('offered on a later start', () {
      late Announcements announcements;
      setUp(() => announcements = Announcements());
      tearDown(() => announcements.dispose());

      Future<void> later(WidgetTester tester, String offer) async {
        store.setLocalSetting('speechModelOffer', offer);
        await tester.pumpWidget(
          OldBrainFixApp(
            store: store,
            voice: voice,
            speech: speech,
            announcements: announcements,
          ),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('at the top, once; the tap downloads that model', (
        tester,
      ) async {
        await later(tester, 'small:download');
        expect(
          announcements.visible,
          'The speech model from the Backup is not on this phone yet. '
          'Download',
        );
        expect(store.speechModelOffer, isNull);
        await tester.tap(find.text(announcements.visible!));
        await tester.pump();
        await tester.pump();
        expect(speech.downloads, [WhisperModel.small.url]);
      });

      testWidgets('one taken from a file: the tap picks the file again', (
        tester,
      ) async {
        await later(tester, 'base:file');
        expect(
          announcements.visible,
          'The speech model from the Backup is not on this phone yet. '
          'Pick its file',
        );
        await tester.tap(find.text(announcements.visible!));
        await tester.pump();
        await tester.pump();
        expect(speech.picks, 1);
        expect(speech.downloads, isEmpty);
      });

      testWidgets('not said, and dropped, where that model is in use', (
        tester,
      ) async {
        speech.installed = WhisperModel.small.sha256;
        await later(tester, 'small:download');
        expect(announcements.visible, isNull);
        expect(store.speechModelOffer, isNull);
      });

      testWidgets('not said, and dropped, where Whisper does not run', (
        tester,
      ) async {
        speech.runs = false;
        await later(tester, 'small:download');
        expect(announcements.visible, isNull);
        expect(store.speechModelOffer, isNull);
      });
    });
  });

  group('Abort on the page Running (obf-1078)', () {
    testWidgets('lets the recording under way end; the others wait, one '
        'waited for is still transcribed', (tester) async {
      final one = notes.capture('', recordings: [first]);
      final two = notes.capture('', recordings: [second]);
      speech
        ..installed = WhisperModel.base.sha256
        ..transcripts[1] = 'buy more sauce'
        ..transcripts[2] = 'call the vet'
        ..transcribeGate = Completer<void>();
      await start(tester);
      await openRunningPage(tester);
      expect(find.text('Transcribing recordings'), findsOneWidget);
      expect(find.text('0 of 2'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('running-abort')));
      expect(find.text('Stopping…'), findsOneWidget);

      speech.transcribeGate?.complete();
      await tester.pumpAndSettle();
      expect(speech.transcribed, [first]);
      expect(notes.byId(one.id)?.text, block('buy more sauce'));
      expect(
        find.text('Stopped: the others wait until the next start.'),
        findsOneWidget,
      );

      // A capture waiting for its Transcript still gets it.
      final transcriber = SpeechScope.of(
        tester.element(find.byType(RunningScreen)),
      )?.transcriber;
      final hash = notes.byId(two.id)?.recordings.single ?? '';
      final waited = transcriber?.transcribed(two.id, hash);
      await tester.pumpAndSettle();
      expect(await waited, isTrue);
      expect(speech.transcribed, [first, second]);
    });

    testWidgets('cancels the speech model\'s download', (tester) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, base);
      for (var i = 0; i < 4; i++) {
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      await showAgenda(tester);
      await openRunningPage(tester);
      expect(find.text('Downloading the speech model'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('running-abort')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(speech.cancels, 1);
      expect(
        find.text('Stopped. The Settings offer the speech model again.'),
        findsOneWidget,
      );
      expect(find.text('Nothing runs in the background.'), findsOneWidget);
    });

    testWidgets('Pause holds the speech model\'s download until Resume '
        '(obf-1325)', (tester) async {
      await start(tester);
      await openModel(tester);
      await choose(tester, base);
      for (var i = 0; i < 4; i++) {
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      await showAgenda(tester);
      await openRunningPage(tester);
      await tester.tap(find.byKey(const ValueKey('running-pause')));
      await tester.pump();
      expect(speech.pauses, 1);
      expect(find.text('Paused'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('running-resume')));
      await tester.pump();
      expect(speech.resumes, 1);
      expect(find.text('Paused'), findsNothing);
      expect(find.text('Downloading the speech model'), findsOneWidget);
    });
  });

  group('Transcripts', () {
    testWidgets('nothing is transcribed without the model', (tester) async {
      notes.capture('', recordings: [first]);
      speech.transcripts[1] = 'buy more sauce';
      await start(tester);
      expect(speech.transcribed, isEmpty);
      expect(notes.all().single.text, '');
    });

    testWidgets('recordings from before the model are transcribed once it '
        'comes', (tester) async {
      final note = notes.capture('', recordings: [first]);
      speech.transcripts[1] = 'buy more sauce';
      await start(tester);
      await openModel(tester);
      await choose(tester, base);
      speech.bring(WhisperModel.base.sha256);
      await tester.pumpAndSettle();

      expect(speech.transcribed, [first]);
      final read = notes.byId(note.id);
      expect(read?.text, block('buy more sauce'));
      // The recording stays.
      expect(notes.recordingBytes(read?.recordings.single ?? ''), first);
      expect(speech.idles, greaterThan(0));
    });

    testWidgets('Whisper is led in with the Area and Topic names and the '
        'app\'s words', (tester) async {
      final places = Places(store);
      final bikes = places.addArea('Fahrradladen');
      places.addTopic(bikes.id, 'Reifenwechsel');
      speech
        ..installed = WhisperModel.base.sha256
        ..transcripts[1] = 'Reifen';
      notes.capture('', recordings: [first]);
      await start(tester);

      final prompts = speech.prompts.single;
      expect(prompts.english, 'Fahrradladen, Reifenwechsel.');
      expect(prompts.german, startsWith(TranscriptPrompts.germanLeadIn));
      expect(prompts.german, contains('Meeting'));
      expect(prompts.german, contains('Deadline'));
      expect(prompts.german, contains('Unsorted, Routine, Agenda.'));
      expect(prompts.german, endsWith('Fahrradladen, Reifenwechsel.'));
    });

    testWidgets('in German the prompt names places and words as the user '
        'reads them', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      Places(store).plantStarterSet({'household', 'kitchen'});
      speech
        ..installed = WhisperModel.base.sha256
        ..transcripts[1] = 'Küche';
      notes.capture('', recordings: [first]);
      await start(tester);

      final prompts = speech.prompts.single;
      expect(prompts.english, 'Haushalt, Küche.');
      expect(prompts.german, contains('Unsortiert, Routine, Agenda.'));
      expect(prompts.german, endsWith('Haushalt, Küche.'));
      expect(
        prompts.german.runes.length,
        lessThanOrEqualTo(TranscriptPrompts.maxLength),
      );
    });

    testWidgets('a new voice Note is transcribed after it is saved, without '
        'holding Capture up', (tester) async {
      speech
        ..installed = WhisperModel.base.sha256
        ..transcripts[1] = 'call the garage'
        ..transcribeGate = Completer<void>();
      await start(tester);
      await openCaptureBy(tester, 'voice');
      // The quick note's line moves while it transcribes (obf-1082).
      await press(tester, find.byKey(const ValueKey('stopRecording')));
      await saveCapture(tester);

      // Saved and back on the Agenda while Whisper still works.
      expect(find.byType(CaptureScreen), findsNothing);
      expect(speech.transcribed, [first]);
      final card = find.byType(NoteCard);
      expect(
        find.descendant(of: card, matching: find.text('Transcribing…')),
        findsOneWidget,
      );

      speech.transcribeGate?.complete();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: card,
          matching: find.textContaining('call the garage'),
        ),
        findsOneWidget,
      );
      expect(find.text('Transcribing…'), findsNothing);
    });

    group('on the quick note (obf-1082)', () {
      final stop = find.byKey(const ValueKey('stopRecording'));
      final transcribing = find.byWidgetPredicate(
        (w) => '${w.key}'.contains('capture-transcribing-'),
      );
      String typed(WidgetTester tester) =>
          tester.widget<TextField>(find.byType(TextField)).controller!.text;

      testWidgets('says it transcribes, then fills the empty text with the '
          'Transcript under its header, nothing under the recording '
          '(obf-1234)', (tester) async {
        speech
          ..installed = WhisperModel.base.sha256
          ..transcripts[1] = 'call the garage'
          ..transcribeGate = Completer<void>();
        await start(tester);
        await openCaptureBy(tester, 'voice');
        await press(tester, stop);

        expect(
          find.descendant(
            of: transcribing,
            matching: find.text('Transcribing…'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: transcribing, matching: find.byType(SweepLine)),
          findsOneWidget,
        );
        expect(typed(tester), '');

        speech.transcribeGate?.complete();
        await tester.pumpAndSettle();
        expect(transcribing, findsNothing);
        expect(typed(tester), block('call the garage'));
        expect(find.text('call the garage'), findsNothing);

        int texts() => store
            .history(notes.all().single.id)
            .where((entry) => entry.field == NoteKeys.text)
            .length;
        final written = texts();
        await saveCapture(tester);
        final note = notes.all().single;
        expect(note.text, block('call the garage'));
        expect(note.transcripts, isEmpty);
        expect(note.removedTranscripts, [store.putAudio(first)]);
        // Saved as it was, the text is not written again.
        expect(texts(), written);
      });

      testWidgets('waits for a pause in typing, then adds the Transcript as '
          'a new paragraph; Open in the editor saves both', (tester) async {
        speech
          ..installed = WhisperModel.base.sha256
          ..transcripts[1] = 'call the garage'
          ..transcribeGate = Completer<void>();
        await start(tester);
        await openCaptureBy(tester, 'voice');
        await press(tester, stop);
        await tester.enterText(find.byType(TextField), 'plumber');
        speech.transcribeGate?.complete();
        await tester.pump();
        await tester.pump();

        // Still typing: it waits.
        expect(transcribing, findsNothing);
        expect(typed(tester), 'plumber');
        await tester.pump(const Duration(milliseconds: 500));
        expect(typed(tester), 'plumber');
        await tester.enterText(find.byType(TextField), 'plumber Monday');
        await tester.pump(const Duration(milliseconds: 900));
        expect(typed(tester), 'plumber Monday');
        await tester.pump(const Duration(milliseconds: 100));
        expect(typed(tester), 'plumber Monday\n\n${block('call the garage')}');
        // The cursor stays where the typing ended.
        expect(
          tester
              .widget<TextField>(find.byType(TextField))
              .controller!
              .selection,
          const TextSelection.collapsed(offset: 14),
        );

        await tap(tester, find.byKey(const ValueKey('captureToEditor')));
        expect(find.byType(NoteEditorScreen), findsOneWidget);
        final note = notes.all().single;
        expect(note.text, 'plumber Monday\n\n${block('call the garage')}');
      });

      testWidgets('a Transcript waiting for a pause in typing is saved with '
          'the text by a Nudge button', (tester) async {
        speech
          ..installed = WhisperModel.base.sha256
          ..transcripts[1] = 'call the garage'
          ..transcribeGate = Completer<void>();
        await start(tester);
        await openCaptureBy(tester, 'voice');
        await press(tester, stop);
        // Ending in a space, as a phone keyboard leaves it.
        await tester.enterText(find.byType(TextField), 'plumber ');
        speech.transcribeGate?.complete();
        await tester.pump();
        expect(typed(tester), 'plumber ');
        await tap(tester, find.byKey(const ValueKey('nudge10')));

        expect(find.byType(CaptureScreen), findsNothing);
        expect(
          notes.all().single.text,
          'plumber\n\n${block('call the garage')}',
        );
      });

      testWidgets('left before it is transcribed, the saved Note keeps the '
          'text typed and gets the Transcript after it', (tester) async {
        speech
          ..installed = WhisperModel.base.sha256
          ..transcripts[1] = 'call the garage'
          ..transcribeGate = Completer<void>();
        await start(tester);
        await openCaptureBy(tester, 'voice');
        await press(tester, stop);
        await tester.enterText(find.byType(TextField), 'plumber');
        await saveCapture(tester);
        expect(find.byType(CaptureScreen), findsNothing);
        expect(notes.all().single.text, 'plumber');

        speech.transcribeGate?.complete();
        await tester.pumpAndSettle();
        expect(
          notes.all().single.text,
          'plumber\n\n${block('call the garage')}',
        );
      });

      testWidgets('a recording that cannot be transcribed stops saying so and '
          'adds nothing', (tester) async {
        speech.installed = WhisperModel.base.sha256;
        await start(tester);
        await openCaptureBy(tester, 'voice');
        await tap(tester, stop);
        expect(transcribing, findsNothing);
        expect(find.byType(SweepLine), findsNothing);
        expect(typed(tester), '');
      });

      testWidgets('without a speech model nothing says it transcribes', (
        tester,
      ) async {
        await start(tester);
        await openCaptureBy(tester, 'voice');
        await tap(tester, stop);
        expect(transcribing, findsNothing);
        expect(find.byType(SweepLine), findsNothing);
      });
    });

    testWidgets('a recording that cannot be transcribed is not tried again '
        'until the next start', (tester) async {
      speech.installed = WhisperModel.base.sha256;
      final note = notes.capture('', recordings: [first]);
      await start(tester);
      expect(speech.transcribed, [first]);
      expect(notes.byId(note.id)?.transcripts, isEmpty);

      notes.edit(note.id, 'something else changes the log');
      await tester.pumpAndSettle();
      expect(speech.transcribed, [first]);
      expect(notes.byId(note.id)?.recordings, hasLength(1));
    });

    testWidgets('silence adds nothing, and the recording counts as '
        'transcribed (obf-1234)', (tester) async {
      speech
        ..installed = WhisperModel.base.sha256
        ..transcripts[1] = '';
      final note = notes.capture('', recordings: [first]);
      await start(tester);
      final read = notes.byId(note.id);
      expect(read?.text, '');
      expect(read?.removedTranscripts, read?.recordings);
      final transcriber = SpeechScope.of(
        tester.element(find.byType(AgendaScreen)),
      )?.transcriber;
      expect(
        transcriber?.isTranscribed(note.id, read!.recordings.single),
        true,
      );
      notes.edit(note.id, 'something else changes the log');
      await tester.pumpAndSettle();
      expect(speech.transcribed, [first]);
    });

    testWidgets('Whisper repeating its lead-in is kept as "no words heard", '
        'speech after it as said', (tester) async {
      final places = Places(store);
      for (final name in ['Arzt', 'Work', 'Meetings']) {
        places.addArea(name);
      }
      speech
        ..installed = WhisperModel.base.sha256
        ..transcripts[1] = ' ${TranscriptPrompts.germanLeadIn}'
        ..transcripts[2] =
            '${TranscriptPrompts.germanLeadIn} Arzt, Meetings, Work. '
            'Morgen um zehn zum Arzt.';
      final echo = notes.capture('', recordings: [first]);
      final said = notes.capture('', recordings: [second]);
      await start(tester);
      expect(notes.byId(echo.id)?.text, '');
      expect(notes.byId(said.id)?.text, block('Morgen um zehn zum Arzt.'));
      final agenda = tester.element(find.byType(AgendaScreen));
      unawaited(openNote(agenda, notes, places, notes.byId(echo.id)!));
      await tester.pumpAndSettle();
      expect(find.textContaining('Notiz auf Deutsch'), findsNothing);
    });

    testWidgets('the editor shows each recording\'s Transcript, a merged '
        'Note\'s too', (tester) async {
      speech
        ..installed = WhisperModel.base.sha256
        ..transcripts[1] = 'sauce from the shop'
        ..transcripts[2] = 'and fresh basil';
      final into = notes.capture('shopping', recordings: [first]);
      now = now.add(const Duration(minutes: 5));
      final merged = notes.capture('', recordings: [second]);
      notes.merge(merged.id, into.id);
      await start(tester);

      final agenda = tester.element(find.byType(AgendaScreen));
      unawaited(openNote(agenda, notes, Places(store), notes.byId(into.id)!));
      await tester.pumpAndSettle();
      final editor = find.byType(NoteEditorScreen);
      final page = find
          .descendant(of: editor, matching: find.byType(Scrollable))
          .first;
      // The merged Note's reads on in the Note's text (#307), the Note's
      // own under the badges.
      for (final text in ['and fresh basil', 'sauce from the shop']) {
        await tester.scrollUntilVisible(
          find.textContaining(text),
          100,
          scrollable: page,
        );
        expect(
          find.descendant(of: editor, matching: find.textContaining(text)),
          findsOneWidget,
        );
      }
    });

    testWidgets('the editor shows a Transcript written while it is open, '
        'further down than it had built', (tester) async {
      speech
        ..installed = WhisperModel.base.sha256
        ..transcripts[1] = 'the garage closes at six'
        ..transcribeGate = Completer<void>();
      // A long text pushes the recording far below the screen.
      final note = notes.capture(
        List.filled(80, 'car').join('\n'),
        recordings: [first],
      );
      await start(tester);
      final agenda = tester.element(find.byType(AgendaScreen));
      unawaited(openNote(agenda, notes, Places(store), notes.byId(note.id)!));
      await tester.pumpAndSettle();
      final editor = find.byType(NoteEditorScreen);
      expect(editor, findsOneWidget);
      expect(find.textContaining('the garage closes at six'), findsNothing);

      speech.transcribeGate?.complete();
      await tester.pumpAndSettle();
      expect(
        notes.byId(note.id)?.text,
        endsWith('car\n\n${block('the garage closes at six')}'),
      );
      await tester.scrollUntilVisible(
        find.textContaining('the garage closes at six'),
        200,
        scrollable: find
            .descendant(of: editor, matching: find.byType(Scrollable))
            .first,
      );
      expect(find.textContaining('the garage closes at six'), findsOneWidget);
    });

    testWidgets('the notes browser finds a Note by its Transcript', (
      tester,
    ) async {
      speech
        ..installed = WhisperModel.base.sha256
        ..transcripts[1] = 'buy more sauce';
      notes.capture('', recordings: [first]);
      notes.capture('call the garage');
      await start(tester);
      await swipeToAreas(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(AreasScreen),
          matching: find.byType(TextField),
        ),
        'SAUCE',
      );
      await tester.pump(BrowserSearchField.pause);
      await tester.pumpAndSettle();

      final card = find.byType(NoteCard);
      expect(card, findsOneWidget);
      // Its Transcript, in its text (obf-1234), found (obf-1047).
      expect(
        find.descendant(
          of: card,
          matching: find.textContaining('buy more sauce'),
        ),
        findsWidgets,
      );
    });
  });

  test(
    'the channel hands the recording and both prompts to the phone',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('io.github.paxel.oldbrainfix/speech');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      MethodCall? asked;
      messenger.setMockMethodCallHandler(channel, (call) async {
        asked = call;
        return 'heard';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final text = await AndroidSpeech().transcribe(
        first,
        const TranscriptPrompts(english: 'Work.', german: 'Notiz. Work.'),
      );

      expect(text, 'heard');
      expect(asked?.method, 'transcribe');
      expect(asked?.arguments, {
        'bytes': first,
        'english': 'Work.',
        'german': 'Notiz. Work.',
      });
    },
  );
}
