import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'found_marks.dart';
import 'import_run.dart' show ReaderBusy;
import 'l10n.dart';
import 'ocr_platform.dart' show GeneratedTextLabel;
import 'place_names.dart';
import 'routine_editor_screen.dart' show deviceWallClock;

/// The speech models Transcripts can be made with (ADR 0007):
/// whisper.cpp's multilingual models, for English and German. One is
/// fetched on request from Old Brain Fix's own GitHub release, never
/// from anywhere else, or picked from a file; kept only when its SHA-256
/// is one of these. Only the chosen one is kept on the Device.
enum WhisperModel {
  /// `base`: the default, and the one the first start offers.
  base(
    file: 'ggml-base.bin',
    // SHA-1 465707469ff3a37a2b9b8d8f89f2f99de7299dac in whisper.cpp's
    // model list; 147,951,465 bytes.
    sha256: '60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe',
    megabytes: 148,
  ),

  /// `small`: better with English words in German speech, but slower.
  small(
    file: 'ggml-small.bin',
    // As on Hugging Face (ggerganov/whisper.cpp); 487,601,967 bytes.
    sha256: '1be3a9b2063867b937e64e2ec7483364a79917e157fa98c5d94b5c1fffea987b',
    megabytes: 488,
  );

  /// Its file name, on the release and in whisper.cpp's model list.
  final String file;

  /// The SHA-256 a model must have to be kept as this one.
  final String sha256;

  /// Its size in megabytes, as told before the download.
  final int megabytes;

  const WhisperModel({
    required this.file,
    required this.sha256,
    required this.megabytes,
  });

  /// The release asset; GitHub may redirect it to its download host.
  Uri get url => Uri.parse(
    'https://github.com/paxel/oldbrainfix/releases/download/whisper-model-v1/$file',
  );

  /// The model whose SHA-256 is [hash], or null when it is none of them.
  static WhisperModel? byHash(String? hash) {
    for (final model in values) {
      if (model.sha256 == hash) return model;
    }
    return null;
  }
}

/// How far a download has come: bytes so far, and of how many (null
/// while unknown).
typedef ModelProgress = ({int received, int? total});

/// The platform seam for Transcripts: Whisper and its model file
/// (android/…/Speech.kt). It moves and hashes the model; [SpeechModel]
/// decides what is kept. Widget tests hand in a fake.
abstract interface class SpeechPlatform {
  /// Whether this platform has a speech layer at all; the speech model
  /// page only shows where it has.
  bool get available;

  /// Whether Whisper runs on this Device.
  Future<bool> supported();

  /// The SHA-256 of the model in use, or null when there is none.
  Future<String?> modelHash();

  /// Downloads [url] to the side; its SHA-256, or null when it failed or
  /// was cancelled. Reports to [progress] on the way.
  Future<String?> download(Uri url);

  /// How far the running download has come.
  Stream<ModelProgress> get progress;

  /// Lets the user pick a model file and copies it to the side; its
  /// SHA-256, or null when none was picked or it could not be read.
  Future<String?> pick();

  /// Stops a download or copy running.
  Future<void> cancel();

  /// Whether the Device is online through mobile data now, where a
  /// download costs the user's data.
  Future<bool> onMobileData();

  /// Keeps the model on the side as the one in use; whether it did.
  Future<bool> install();

  /// Drops the model on the side.
  Future<void> discard();

  /// Drops the model in use.
  Future<void> remove();

  /// The Transcript of the voice recording [bytes], Whisper led in with
  /// the one of [prompts] in the recording's language; null when it
  /// could not be transcribed.
  Future<String?> transcribe(Uint8List bytes, TranscriptPrompts prompts);

  /// Nothing more to transcribe for now: the model's memory can go.
  Future<void> idle();
}

/// No speech layer: the default where none is handed in.
class NoSpeech implements SpeechPlatform {
  const NoSpeech();

  @override
  bool get available => false;

  @override
  Future<bool> supported() async => false;

  @override
  Future<String?> modelHash() async => null;

  @override
  Future<String?> download(Uri url) async => null;

  @override
  Stream<ModelProgress> get progress => const Stream.empty();

  @override
  Future<String?> pick() async => null;

  @override
  Future<void> cancel() async {}

  @override
  Future<bool> onMobileData() async => false;

  @override
  Future<bool> install() async => false;

  @override
  Future<void> discard() async {}

  @override
  Future<void> remove() async {}

  @override
  Future<String?> transcribe(
    Uint8List bytes,
    TranscriptPrompts prompts,
  ) async => null;

  @override
  Future<void> idle() async {}
}

/// whisper.cpp built into the app, behind the app's method channel; the
/// model downloaded with Android's own HTTPS client. No Google library.
class AndroidSpeech implements SpeechPlatform {
  static const _channel = MethodChannel('io.github.paxel.oldbrainfix/speech');
  final _progress = StreamController<ModelProgress>.broadcast();

  AndroidSpeech() {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'progress') return;
      final args = call.arguments as Map<Object?, Object?>;
      final total = (args['total'] as num?)?.toInt() ?? -1;
      _progress.add((
        received: (args['received'] as num?)?.toInt() ?? 0,
        total: total > 0 ? total : null,
      ));
    });
  }

  @override
  bool get available => true;

  @override
  Future<bool> supported() async => await _ask<bool>('supported') ?? false;

  @override
  Future<String?> modelHash() => _ask<String>('modelHash');

  @override
  Future<String?> download(Uri url) => _ask<String>('download', '$url');

  @override
  Stream<ModelProgress> get progress => _progress.stream;

  @override
  Future<String?> pick() => _ask<String>('pick');

  @override
  Future<void> cancel() => _ask<void>('cancel');

  @override
  Future<bool> onMobileData() async =>
      await _ask<bool>('onMobileData') ?? false;

  @override
  Future<bool> install() async => await _ask<bool>('install') ?? false;

  @override
  Future<void> discard() => _ask<void>('discard');

  @override
  Future<void> remove() => _ask<void>('remove');

  @override
  Future<String?> transcribe(Uint8List bytes, TranscriptPrompts prompts) =>
      _ask<String>('transcribe', {
        'bytes': bytes,
        'english': prompts.english,
        'german': prompts.german,
      });

  @override
  Future<void> idle() => _ask<void>('idle');

  static Future<T?> _ask<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// Where the speech model stands on this Device.
enum ModelStatus {
  /// Looking whether there is one, and checking it.
  checking,

  /// Whisper does not run on this Device.
  unsupported,

  /// None yet: it can be downloaded or picked.
  missing,

  /// One being downloaded or copied in, then checked; the model in use
  /// before, if any, stays in use meanwhile.
  fetching,

  /// Checked against a [WhisperModel]'s SHA-256 and in use.
  ready,
}

/// How fetching the speech model ended.
enum ModelOutcome {
  /// Checked and in use.
  installed,

  /// Stopped by the user, or no file picked.
  cancelled,

  /// The download or copy broke off.
  failed,

  /// Not the expected model: not kept.
  mismatch,
}

/// The speech model on this Device: checked against the pinned checksums
/// once per start before anything is transcribed, fetched on request,
/// and kept only when it is one of the [WhisperModel]s. A model fetched
/// takes the place of the one in use only once it is checked, so the
/// one before is gone then and not earlier. With a [store] it keeps the
/// model in use there and how it came, which a Backup carries
/// (obf-1098), and drops a restored Backup's offer of that model.
class SpeechModel extends ChangeNotifier {
  final SpeechPlatform platform;

  /// Where the model in use is noted; none in tests that need no Backup.
  final Store? store;

  late final StreamSubscription<ModelProgress> _progressing;
  var _status = ModelStatus.checking;
  WhisperModel? _current;
  WhisperModel? _target;
  ModelProgress _progress = (received: 0, total: null);
  var _downloading = false;
  var _cancelling = false;
  var _disposed = false;

  SpeechModel(this.platform, {this.store}) {
    _progressing = platform.progress.listen((progress) {
      _progress = progress;
      _changed();
    });
  }

  ModelStatus get status => _status;

  /// The checked model in use, or null while there is none; it stays in
  /// use while another one is fetched.
  WhisperModel? get current => _current;

  /// The model chosen: the one being downloaded, else the one in use.
  WhisperModel? get chosen => _target ?? _current;

  /// How far the download running has come.
  ModelProgress get progress => _progress;

  /// Whether the fetch running is a download, not a picked file.
  bool get downloading => _downloading;

  /// Looks whether a model is here and whether it is one of the pinned
  /// ones; a model that is not is dropped, and so is a fetch cut off
  /// when the app was last closed. A model in place from before the
  /// choice was noted counts as downloaded.
  Future<void> check() async {
    _current = null;
    _set(ModelStatus.checking);
    if (!await platform.supported()) return _set(ModelStatus.unsupported);
    await platform.discard();
    final hash = await platform.modelHash();
    _current = WhisperModel.byHash(hash);
    if (_current != null) {
      _note(_current, SpeechModelSource.download, kept: true);
      return _set(ModelStatus.ready);
    }
    if (hash != null) await platform.remove();
    _note(null, SpeechModelSource.download);
    _set(ModelStatus.missing);
  }

  /// Notes [model] as the one in use, come by [source], or that there
  /// is none (null); with [kept], a source noted for it already stays.
  /// An offer of the model in use is dropped.
  void _note(
    WhisperModel? model,
    SpeechModelSource source, {
    bool kept = false,
  }) {
    final store = this.store;
    if (store == null || _disposed) return;
    final noted = store.speechModelChoice;
    final choice = model == null
        ? null
        : kept && noted?.name == model.name
        ? noted
        : (name: model.name, source: source);
    if (noted != choice) store.speechModelChoice = choice;
    if (model != null && store.speechModelOffer?.name == model.name) {
      store.dropSpeechModelOffer();
    }
  }

  /// Downloads [model] from its release asset and, once it is checked,
  /// uses it instead of the one in use.
  Future<ModelOutcome> download([WhisperModel model = WhisperModel.base]) =>
      _fetch(
        () => platform.download(model.url),
        target: model,
        nothing: ModelOutcome.failed,
      );

  /// Takes the model from a file the user picks: either [WhisperModel],
  /// told apart by its SHA-256.
  Future<ModelOutcome> pick() =>
      _fetch(platform.pick, target: null, nothing: ModelOutcome.cancelled);

  /// Stops the download or copy running.
  Future<void> cancel() async {
    if (_status != ModelStatus.fetching) return;
    _cancelling = true;
    await platform.cancel();
  }

  /// Fetches a model to the side with [fetch] and keeps it when its
  /// checksum is [target]'s, or any pinned one's for a picked file
  /// (null [target]); [nothing] is the outcome when [fetch] brings none
  /// and no one cancelled. Whatever the outcome, the model in use before
  /// stays until a new one took its place.
  Future<ModelOutcome> _fetch(
    Future<String?> Function() fetch, {
    required WhisperModel? target,
    required ModelOutcome nothing,
  }) async {
    if (_status != ModelStatus.missing && _status != ModelStatus.ready) {
      return ModelOutcome.cancelled;
    }
    _target = target;
    _downloading = target != null;
    _cancelling = false;
    _progress = (received: 0, total: null);
    _set(ModelStatus.fetching);
    final hash = await fetch();
    final fetched = WhisperModel.byHash(hash);
    final expected = fetched != null && (target == null || fetched == target);
    final outcome = hash == null
        ? (_cancelling ? ModelOutcome.cancelled : nothing)
        : expected
        ? (await platform.install()
              ? ModelOutcome.installed
              : ModelOutcome.failed)
        : ModelOutcome.mismatch;
    if (outcome == ModelOutcome.installed) {
      _current = fetched;
      _note(
        fetched,
        target == null ? SpeechModelSource.file : SpeechModelSource.download,
      );
    } else {
      await platform.discard();
    }
    _target = null;
    _set(_current == null ? ModelStatus.missing : ModelStatus.ready);
    return outcome;
  }

  void _set(ModelStatus status) {
    _status = status;
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_progressing.cancel());
    super.dispose();
  }
}

/// Transcribes voice recordings in the background, one at a time, while
/// a speech model is in use: each new one after its Note is saved, and
/// those from before the model came. Whisper is led in with the Area and
/// Topic names as the user reads them, and for German speech with the
/// English words German is full of ([TranscriptPrompts]); what Whisper
/// only repeats of that lead-in is taken out of the Transcript. A
/// recording that cannot be transcribed is left alone until the next
/// start; it is never lost, as the recording itself is always kept.
/// Asked to, it transcribes one recording again, ahead of the others
/// and whether or not it has a Transcript ([transcribeAgain]). A voice
/// capture said into a Shopping List gets the items said added to it
/// with its last Transcript, once ([ShoppingLists.addOwedLines], #311).
class Transcriber extends ChangeNotifier {
  final Notes notes;
  final SpeechModel model;
  final SpeechPlatform platform;

  /// Recordings that could not be transcribed since the start.
  final _skipped = <String>{};

  /// Recordings the user asked to transcribe again, oldest ask first.
  final _asked = <({String noteId, String hash, Completer<bool> done})>[];

  /// Who waits for a recording's first Transcript, by its hash.
  final _waiting = <String, List<Completer<bool>>>{};
  String? _current;
  var _running = false;
  var _queued = false;

  /// The log changed while transcribing: look once more at the end.
  var _again = false;
  var _disposed = false;

  /// The app's strings in the user's language, once the app has them.
  AppLocalizations? _texts;

  Transcriber({
    required this.notes,
    required this.model,
    required this.platform,
  }) {
    notes.store.addListener(_kick);
    model.addListener(_kick);
    _kick();
  }

  /// The recording being transcribed, by its hash; null while none is.
  String? get current => _current;

  /// Since when it transcribes without a rest, and how many of how many
  /// recordings it took meanwhile; null while it rests (obf-1078).
  ReaderBusy? get busy => _busy;
  ReaderBusy? _busy;

  /// Whether Abort on the page Running stopped it (obf-1078): the
  /// recording under way ends and is kept; of the others, only those
  /// asked for again or waited for are transcribed, until [goOn] or the
  /// next start.
  bool get stopped => _stopped;
  var _stopped = false;

  /// Stops it as [stopped] says.
  void stop() {
    if (_stopped || _disposed) return;
    _stopped = true;
    notifyListeners();
  }

  /// Transcribes the recordings waiting again, after [stop].
  void goOn() {
    if (!_stopped || _disposed) return;
    _stopped = false;
    notifyListeners();
    _kick();
  }

  /// Names the Starter Set's places and the app's words in the language
  /// of [t] in the prompts from now on.
  void setTexts(AppLocalizations t) => _texts = t;

  /// The prompts for the next recording: the Areas and Topics as they
  /// are now, as the user reads them.
  TranscriptPrompts prompts() {
    final t = _texts;
    return TranscriptPrompts.forPlaces(
      Places(notes.store),
      terms: t == null ? const [] : [t.unsorted, t.routine, t.agenda],
      areaName: t == null ? null : (area) => areaName(t, area),
      topicName: t == null ? null : (topic) => topicName(t, topic),
    );
  }

  /// The Transcript of the recording [hash] of the Note [noteId] as it
  /// is now, or null when it has none.
  String? transcriptOf(String noteId, String hash) =>
      notes.byId(noteId)?.transcripts[hash];

  /// Transcribes the recording [hash] of the Note [noteId] again, after
  /// the one running if any, and keeps the result as its Transcript in
  /// place of the one before or of a removed one; whether it did. A
  /// recording that could not be transcribed before is tried again.
  Future<bool> transcribeAgain(String noteId, String hash) {
    if (_disposed || model.current == null) return Future.value(false);
    final done = Completer<bool>();
    _asked.add((noteId: noteId, hash: hash, done: done));
    _kick();
    return done.future;
  }

  /// Waits for the recording [hash] of the Note [noteId] to have a
  /// Transcript, as a capture sorted into a Shopping List does (#124);
  /// whether it got one. False at once without a model, and as soon as it
  /// could not be transcribed; one that could not be before is tried
  /// again.
  Future<bool> transcribed(String noteId, String hash) {
    if (transcriptOf(noteId, hash) != null) return Future.value(true);
    if (_disposed || model.current == null) return Future.value(false);
    if (_skipped.contains(hash)) return transcribeAgain(noteId, hash);
    final done = Completer<bool>();
    (_waiting[hash] ??= []).add(done);
    _kick();
    return done.future;
  }

  /// Starts transcribing once whatever changed the log is done, unless
  /// it runs already.
  void _kick() {
    if (_running) _again = true;
    if (_queued || _running || model.current == null) return;
    _queued = true;
    scheduleMicrotask(() {
      _queued = false;
      if (!_disposed) unawaited(_run());
    });
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    _again = false;
    Completer<bool>? waiting;
    var took = 0;
    try {
      while (!_disposed && model.current != null) {
        final asked = _asked.isEmpty ? null : _asked.removeAt(0);
        waiting = asked?.done;
        final left = notes
            .untranscribed()
            .where((r) => !_skipped.contains(r.hash))
            .toList();
        // Stopped, only what someone waits for is taken (obf-1078).
        final next = asked == null
            ? _stopped
                  ? left.where((r) => _waiting.containsKey(r.hash)).firstOrNull
                  : left.firstOrNull
            : (noteId: asked.noteId, hash: asked.hash);
        if (next == null) break;
        final bytes = notes.recordingBytes(next.hash);
        String? text;
        if (bytes != null) {
          _busy = (
            since: _busy?.since ?? DateTime.now(),
            done: took,
            of:
                took +
                1 +
                _asked.length +
                (_stopped ? 0 : left.length - (asked == null ? 1 : 0)),
          );
          took++;
          _current = next.hash;
          notifyListeners();
          final lead = prompts();
          final heard = await platform.transcribe(bytes, lead);
          if (_disposed) return;
          text = heard == null ? null : lead.guard(heard);
          _current = null;
        }
        // Still there: the Note may have been trashed meanwhile.
        final note = notes.byId(next.noteId);
        final kept =
            text != null && note != null && note.recordings.contains(next.hash);
        if (text == null) {
          _skipped.add(next.hash);
        } else if (kept) {
          _skipped.remove(next.hash);
          // A voice capture said into a Shopping List gets the items said
          // as Lines with it, once (#311).
          final transcript = text;
          notes.store.batch(() {
            notes.setTranscript(next.noteId, next.hash, transcript);
            ShoppingLists(notes.store)
                .addOwedLines(next.noteId, deviceWallClock);
          });
        }
        waiting?.complete(kept);
        waiting = null;
        for (final waits
            in _waiting.remove(next.hash) ?? const <Completer<bool>>[]) {
          waits.complete(kept);
        }
        notifyListeners();
      }
      await platform.idle();
    } finally {
      _running = false;
      waiting?.complete(false);
      // Without a model, or gone: nothing asked for is transcribed.
      if (_disposed || model.current == null) _dropAsked();
      if (_busy != null) {
        _busy = null;
        if (!_disposed) notifyListeners();
      }
    }
    if (_again) _kick();
  }

  /// Tells everyone still waiting that their recording was not
  /// transcribed.
  void _dropAsked() {
    for (final asked in _asked) {
      asked.done.complete(false);
    }
    _asked.clear();
    for (final waits in _waiting.values.expand((all) => all)) {
      waits.complete(false);
    }
    _waiting.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _dropAsked();
    notes.store.removeListener(_kick);
    model.removeListener(_kick);
    super.dispose();
  }
}

/// Hands the app's speech model and [Transcriber] down to every screen.
class SpeechScope extends InheritedWidget {
  final SpeechModel model;
  final Transcriber transcriber;

  const SpeechScope({
    super.key,
    required this.model,
    required this.transcriber,
    required super.child,
  });

  /// The app's [SpeechScope], or null where there is none; read once, so
  /// it does not listen.
  static SpeechScope? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SpeechScope>();

  @override
  bool updateShouldNotify(SpeechScope oldWidget) =>
      model != oldWidget.model || transcriber != oldWidget.transcriber;
}

/// The Transcript of the voice recording [hash] of the Note [noteId],
/// shown under its play button: [transcript] as read with the Note, and
/// whatever the [Transcriber] writes while it shows. While the recording
/// is being transcribed it says so; with no Transcript it shows nothing.
/// A card shows the first few lines when [compact] is set; [labelled],
/// on a full card, shows it whole and dimmed under the word "Transcript",
/// so it does not read as typed text.
class TranscriptText extends StatefulWidget {
  final String noteId;
  final String hash;
  final String? transcript;
  final bool compact;
  final bool labelled;

  const TranscriptText({
    super.key,
    required this.noteId,
    required this.hash,
    required this.transcript,
    this.compact = true,
    this.labelled = false,
  });

  @override
  State<TranscriptText> createState() => _TranscriptTextState();
}

class _TranscriptTextState extends State<TranscriptText> {
  Transcriber? _transcriber;
  late String? _text = widget.transcript;
  var _transcribing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final transcriber = SpeechScope.of(context)?.transcriber;
    if (transcriber == _transcriber) return;
    _transcriber?.removeListener(_changed);
    _transcriber = transcriber?..addListener(_changed);
    _transcribing = transcriber?.current == widget.hash;
    // Written since the Note was read: a lazy list builds this late.
    _text ??= transcriber?.transcriptOf(widget.noteId, widget.hash);
  }

  @override
  void didUpdateWidget(TranscriptText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.transcript != oldWidget.transcript) _text = widget.transcript;
  }

  @override
  void dispose() {
    _transcriber?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final transcriber = _transcriber;
    if (transcriber == null) return;
    final transcribing = transcriber.current == widget.hash;
    final text = _text ?? transcriber.transcriptOf(widget.noteId, widget.hash);
    if (transcribing == _transcribing && text == _text) return;
    setState(() {
      _transcribing = transcribing;
      _text = text;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      fontStyle: FontStyle.italic,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final text = _text;
    if (text == null && !_transcribing) return const SizedBox.shrink();
    final labelled = widget.labelled;
    final compact = widget.compact && !labelled;
    // Transcribed again, the Transcript before gives way meanwhile.
    final Widget shown = switch (text) {
      _ when _transcribing => Text(t.transcribing, style: quiet),
      null => Text(t.transcribing, style: quiet),
      '' => Text(t.noWordsHeard, style: quiet),
      // The places a search or the find bar found in it (obf-1047).
      _ => foundText(
        context,
        text,
        FindScope.of(
          context,
          widget.noteId,
          FindingPart.transcript,
          widget.hash,
        ),
        maxLines: compact ? 3 : null,
        overflow: compact ? TextOverflow.ellipsis : null,
        style: labelled
            ? theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              )
            : compact
            ? theme.textTheme.bodyMedium
            : theme.textTheme.bodyLarge,
      ),
    };
    return Padding(
      // Apart from the play button; nothing at all while there is no text.
      padding: EdgeInsets.only(top: compact ? 4 : 8),
      child: labelled
          ? GeneratedTextLabel(label: t.transcriptLabel, child: shown)
          : shown,
    );
  }
}
