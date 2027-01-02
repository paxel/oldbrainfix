import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'app_lock.dart';
import 'area_deletion.dart';
import 'attachment_reader.dart';
import 'auto_sync.dart';
import 'import_run.dart';
import 'l10n.dart';
import 'look.dart';
import 'mail_fetch.dart';
import 'ocr_platform.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'place_names.dart';
import 'profile.dart';
import 'schedule_text.dart';
import 'speech_platform.dart';
import 'spotlight.dart';
import 'system_bars.dart';
import 'trash_emptying.dart';

/// The most jobs stopped the page Running keeps listing, the newest
/// first.
const maxStoppedJobs = 10;

/// What a job of the page Running is (obf-1078).
enum RunningKind {
  /// A sync of this Device, one per counterpart (obf-1324): a round of
  /// the shared folder or a join of a paired Device.
  sync,
  import,
  transcripts,
  photoTexts,
  attachmentTexts,
  speechModel,
  areaDeletion,

  /// "Empty the trash now" (obf-1095), offered no Abort.
  trashEmptying,

  /// A fetch of the Mailbox (obf-1323), offered Abort alone: the Mails
  /// it did not take stay in the Mailbox for the next one.
  mail,
}

/// One job running beside the app, as its row on the page Running shows
/// it: what it is, how far it is when that is known ([done] of [of]),
/// since when, whether Abort or Pause was pressed and it is [stopping]
/// at its next safe point, and whether Pause holds it ([paused],
/// obf-1325).
class RunningJob {
  final RunningKind kind;
  final DateTime? since;
  final int? done;
  final int? of;
  final bool stopping;

  /// Whether Pause was pressed and it is held at its next safe point.
  final bool pausing;
  final bool paused;

  /// The Import, for [RunningKind.import].
  final ImportJob? import;

  /// The Area, for [RunningKind.areaDeletion]; null once it is gone.
  final Area? area;

  /// The Area's id, for [RunningKind.areaDeletion].
  final String? areaId;

  /// Whether the speech model is downloaded, not copied from a file.
  final bool downloading;

  /// Who a [RunningKind.sync] is with (obf-1324): a paired Device's id,
  /// or [AutoSync.folderId] for the shared folder.
  final String? counterpart;

  const RunningJob(
    this.kind, {
    this.since,
    this.done,
    this.of,
    this.stopping = false,
    this.pausing = false,
    this.paused = false,
    this.import,
    this.area,
    this.areaId,
    this.downloading = false,
    this.counterpart,
  });
}

/// One job Abort stopped, as the page Running lists it under "Stopped":
/// how far it came ([done] of [of]) where that counts, and for a sync
/// whom it was with ([counterpart]).
class StoppedJob {
  final RunningKind kind;
  final int? done;
  final int? of;
  final ImportJob? import;
  final Area? area;
  final String? counterpart;

  const StoppedJob(
    this.kind, {
    this.done,
    this.of,
    this.import,
    this.area,
    this.counterpart,
  });
}

/// Whether a job of [kind] can go on where it stopped, so the page
/// Running offers Pause and Resume for it (obf-1325): not an Area being
/// deleted, the trash being emptied, nor a fetch of the Mailbox
/// (obf-1323), whose next one takes what it left.
bool pausable(RunningKind kind) =>
    kind != RunningKind.areaDeletion &&
    kind != RunningKind.trashEmptying &&
    kind != RunningKind.mail;

/// Every job that runs beside the app, read from where each runs
/// (obf-1078): a sync with a Device, an Import, the Transcripts, Photo
/// Texts and Attachment Texts being read, the speech model being
/// fetched, an Area being deleted, the trash being emptied, the Mailbox
/// being fetched (obf-1323). Abort stops a job at its next safe
/// point: an Import or an Area deletion before its next Note, keeping
/// what it did; a sync round or a recording, photo or file under way
/// ends first, then the automatic syncs pause or the others wait, until
/// Go on or the next start; the speech model's fetch is cancelled; the
/// trash being emptied is not offered Abort. What
/// Abort stopped stays listed while the app runs, at most
/// [maxStoppedJobs]. It tells its listeners whenever a job starts, moves
/// on or ends.
class Running extends ChangeNotifier {
  final AutoSync? sync;
  final ImportJobs? imports;
  final AreaDeletions? deletions;
  final TrashEmptying? emptying;
  final Transcriber? transcriber;
  final PhotoReader? photos;
  final AttachmentReader? files;
  final SpeechModel? model;
  final MailFetcher? mail;

  /// Where the name of an Area being deleted is read.
  final Places places;

  /// The wall clock "Since 14:32" is read on.
  final DateTime Function() clock;

  var _jobs = const <RunningJob>[];
  final _stopped = <StoppedJob>[];

  ImportJob? _import;
  DateTime? _importSince;
  final _deleting = <String, ({DateTime since, Area? area})>{};
  DateTime? _emptyingSince;
  DateTime? _modelSince;
  var _modelAborted = false;
  var _disposed = false;

  Running({
    required this.places,
    this.sync,
    this.imports,
    this.deletions,
    this.emptying,
    this.transcriber,
    this.photos,
    this.files,
    this.model,
    this.mail,
    this.clock = DateTime.now,
  }) {
    for (final source in _sources) {
      source.addListener(_update);
    }
    _update();
  }

  List<Listenable> get _sources => [
    ?sync,
    ?sync?.syncing,
    ?sync?.syncingWith,
    ?imports?.running,
    ?deletions,
    ?emptying,
    ?transcriber,
    ?photos,
    ?files,
    ?model,
    ?mail,
  ];

  /// The jobs running now.
  List<RunningJob> get jobs => _jobs;

  /// The jobs Abort stopped until the next start, read from where they
  /// stop: the syncs that no longer run and the readers; then the others
  /// it stopped, the newest first.
  List<StoppedJob> get stopped => [
    if (sync case final sync?)
      for (final id in sync.stopped)
        if (!_syncingWith(id)) StoppedJob(RunningKind.sync, counterpart: id),
    for (final (kind, reader) in _readers)
      if (_aborted.contains(kind) && reader.busy == null) StoppedJob(kind),
    ..._stopped,
  ];

  bool _syncingWith(String id) =>
      sync?.syncingWith.value.any((w) => w.id == id) ?? false;

  /// The readers Abort stopped until the next start; the others stopped
  /// are held by Pause.
  final _aborted = <RunningKind>{};

  List<(RunningKind, _Reader)> get _readers => [
    if (transcriber case final t?)
      (
        RunningKind.transcripts,
        _Reader(() => t.busy, () => t.stopped, t.stop, t.goOn),
      ),
    if (photos case final p?)
      (
        RunningKind.photoTexts,
        _Reader(() => p.busy, () => p.stopped, p.stop, p.goOn),
      ),
    if (files case final f?)
      (
        RunningKind.attachmentTexts,
        _Reader(() => f.busy, () => f.stopped, f.stop, f.goOn),
      ),
  ];

  /// Stops [job] at its next safe point, for good: a sync until a sync
  /// by hand or the next start, a reader until the next start
  /// (obf-1325).
  void abort(RunningJob job) {
    switch (job.kind) {
      case RunningKind.sync:
        if (job.counterpart case final id?) sync?.abort(id);
      case RunningKind.import:
        job.import?.abort();
      case RunningKind.transcripts ||
          RunningKind.photoTexts ||
          RunningKind.attachmentTexts:
        for (final (kind, reader) in _readers) {
          if (kind == job.kind) {
            _aborted.add(kind);
            reader.stop();
            _update();
          }
        }
      case RunningKind.speechModel:
        final model = this.model;
        if (model == null || _modelAborted) return;
        _modelAborted = true;
        _update();
        unawaited(model.cancel());
      case RunningKind.areaDeletion:
        if (job.areaId case final id?) deletions?.abort(id);
      case RunningKind.mail:
        mail?.abort();
      case RunningKind.trashEmptying:
        break;
    }
  }

  /// Holds [job] at its next safe point, until [resume] or the end of
  /// the app (obf-1325).
  void pause(RunningJob job) {
    switch (job.kind) {
      case RunningKind.sync:
        if (job.counterpart case final id?) sync?.pause(id);
      case RunningKind.import:
        job.import?.pause();
      case RunningKind.transcripts ||
          RunningKind.photoTexts ||
          RunningKind.attachmentTexts:
        for (final (kind, reader) in _readers) {
          if (kind == job.kind) reader.stop();
        }
      case RunningKind.speechModel:
        unawaited(model?.pause());
      case RunningKind.areaDeletion ||
          RunningKind.trashEmptying ||
          RunningKind.mail:
        break;
    }
  }

  /// Goes on with [job] where [pause] held it.
  void resume(RunningJob job) {
    switch (job.kind) {
      case RunningKind.sync:
        if (job.counterpart case final id?) sync?.resume(id);
      case RunningKind.import:
        job.import?.resume();
      case RunningKind.transcripts ||
          RunningKind.photoTexts ||
          RunningKind.attachmentTexts:
        for (final (kind, reader) in _readers) {
          if (kind == job.kind) reader.goOn();
        }
      case RunningKind.speechModel:
        unawaited(model?.resume());
      case RunningKind.areaDeletion ||
          RunningKind.trashEmptying ||
          RunningKind.mail:
        break;
    }
  }

  void _push(StoppedJob job) {
    _stopped.insert(0, job);
    if (_stopped.length > maxStoppedJobs) _stopped.removeLast();
  }

  void _update() {
    if (_disposed) return;
    final now = clock();
    final jobs = <RunningJob>[];
    if (sync case final sync?) {
      final running = <String>{};
      for (final with_ in sync.syncingWith.value) {
        running.add(with_.id);
        jobs.add(
          RunningJob(
            RunningKind.sync,
            since: with_.since,
            stopping: sync.stopped.contains(with_.id),
            pausing: sync.held.contains(with_.id),
            counterpart: with_.id,
          ),
        );
      }
      // Held by Pause and not syncing now (obf-1325).
      for (final id in sync.held) {
        if (running.contains(id)) continue;
        jobs.add(RunningJob(RunningKind.sync, paused: true, counterpart: id));
      }
    }
    final import = imports?.running.value;
    if (!identical(import, _import)) {
      final before = _import;
      before?.removeListener(_update);
      if (before?.stopped case final at?) {
        _push(
          StoppedJob(
            RunningKind.import,
            done: at.done,
            of: at.of,
            import: before,
          ),
        );
      }
      _import = import;
      _importSince = import == null ? null : now;
      import?.addListener(_update);
    }
    if (import != null) {
      jobs.add(
        RunningJob(
          RunningKind.import,
          since: _importSince,
          done: import.of == null ? null : import.written,
          of: import.of,
          stopping: import.aborting,
          paused: import.paused,
          import: import,
        ),
      );
    }
    for (final (kind, reader) in _readers) {
      final busy = reader.busy;
      if (busy == null) {
        // Held by Pause, nothing being read (obf-1325).
        if (reader.stopped && !_aborted.contains(kind)) {
          jobs.add(RunningJob(kind, paused: true));
        }
        continue;
      }
      jobs.add(
        RunningJob(
          kind,
          since: busy.since,
          done: busy.done,
          of: busy.of,
          stopping: reader.stopped && _aborted.contains(kind),
          pausing: reader.stopped && !_aborted.contains(kind),
        ),
      );
    }
    final model = this.model;
    if (model != null && model.status == ModelStatus.fetching) {
      final progress = model.progress;
      jobs.add(
        RunningJob(
          RunningKind.speechModel,
          since: _modelSince ??= now,
          done: model.downloading ? progress.received : null,
          of: model.downloading ? progress.total : null,
          stopping: _modelAborted,
          paused: model.paused,
          downloading: model.downloading,
        ),
      );
    } else if (_modelSince != null) {
      if (_modelAborted) _push(const StoppedJob(RunningKind.speechModel));
      _modelSince = null;
      _modelAborted = false;
    }
    if (deletions case final deletions?) {
      for (final stopped in deletions.takeStopped()) {
        _push(
          StoppedJob(
            RunningKind.areaDeletion,
            done: stopped.moved,
            of: stopped.of,
            area:
                _deleting[stopped.areaId]?.area ??
                places.areaById(stopped.areaId),
          ),
        );
      }
      final ids = deletions.areaIds;
      _deleting.removeWhere((id, _) => !ids.contains(id));
      for (final id in ids) {
        final at = _deleting[id] ??= (since: now, area: places.areaById(id));
        final far = deletions.of(id);
        jobs.add(
          RunningJob(
            RunningKind.areaDeletion,
            since: at.since,
            done: far?.of == null ? null : far?.moved,
            of: far?.of,
            stopping: deletions.aborting(id),
            area: at.area,
            areaId: id,
          ),
        );
      }
    }
    if (emptying?.running ?? false) {
      jobs.add(
        RunningJob(RunningKind.trashEmptying, since: _emptyingSince ??= now),
      );
    } else {
      _emptyingSince = null;
    }
    if (mail case final mail?) {
      if (mail.takeStopped() case (:final done, :final of)) {
        _push(StoppedJob(RunningKind.mail, done: done, of: of));
      }
      if (mail.run case final run?) {
        jobs.add(
          RunningJob(
            RunningKind.mail,
            since: run.since,
            done: run.of == null ? null : run.done,
            of: run.of,
            stopping: run.stopping,
          ),
        );
      }
    }
    _jobs = List.unmodifiable(jobs);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final source in _sources) {
      source.removeListener(_update);
    }
    _import?.removeListener(_update);
    super.dispose();
  }
}

/// The parts of a reader beside the app the page Running reads: the
/// [Transcriber], the [PhotoReader] and the [AttachmentReader] alike.
class _Reader {
  final ReaderBusy? Function() _busy;
  final bool Function() _stopped;
  final void Function() stop;
  final void Function() goOn;

  _Reader(this._busy, this._stopped, this.stop, this.goOn);

  ReaderBusy? get busy => _busy();
  bool get stopped => _stopped();
}

/// Hands the app's [Running] down to the bars' activity icon and the
/// buttons that open the page Running.
class RunningScope extends InheritedWidget {
  final Running running;

  const RunningScope({super.key, required this.running, required super.child});

  /// The app's [Running], or null where there is none; read once, so it
  /// does not listen.
  static Running? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RunningScope>()?.running;

  @override
  bool updateShouldNotify(RunningScope oldWidget) =>
      running != oldWidget.running;
}

/// The name of the page Running's route, so its own activity icon does
/// not open it again.
const runningRouteName = 'running';

/// Whether the page Running can be opened from [context]: inside the app,
/// while it is not locked, as it names Areas and folders.
bool mayOpenRunning(BuildContext context) =>
    RunningScope.of(context) != null &&
    !(LockScope.of(context)?.locked ?? false);

/// Opens the page Running (obf-1078) from the bar's activity icon, a
/// line or a button; nothing on the page itself, without the app or
/// while it is locked.
void openRunning(BuildContext context) {
  final running = RunningScope.of(context);
  if (running == null || !mayOpenRunning(context)) return;
  if (ModalRoute.of(context)?.settings.name == runningRouteName) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: runningRouteName),
      builder: (_) => RunningScreen(running: running),
    ),
  );
}

/// The page Running (obf-1078): a card for each job beside the app with
/// what it does, how far it is when known, since when and Abort, which
/// reads "Stopping…" until the job stops; "Nothing runs in the
/// background." without any; under "Stopped" what Abort stopped, the
/// paused ones with Go on. It closes when the app locks.
class RunningScreen extends StatefulWidget {
  final Running running;

  const RunningScreen({super.key, required this.running});

  @override
  State<RunningScreen> createState() => _RunningScreenState();
}

class _RunningScreenState extends State<RunningScreen> {
  AppLock? _lock;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lock = LockScope.of(context);
    if (identical(lock, _lock)) return;
    _lock?.removeListener(_locked);
    _lock = lock?..addListener(_locked);
  }

  /// Leaves the page once the app locks: it names Areas and folders.
  void _locked() {
    if (!mounted || !(_lock?.locked ?? false)) return;
    // Gone already where the lock cleared the browser.
    if (ModalRoute.of(context) case final route? when route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  void dispose() {
    _lock?.removeListener(_locked);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final weak = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: pageBar(context, title: t.jobsTitle),
      body: ListenableBuilder(
        listenable: widget.running,
        builder: (context, _) {
          final jobs = widget.running.jobs;
          final stopped = widget.running.stopped;
          // The first row offering Pause or Resume carries its tip
          // (obf-1325).
          final pauseFirst = jobs.where(_offersPause).firstOrNull;
          return ListView(
            padding: clearOfSystemBars(
              context,
              const EdgeInsets.fromLTRB(16, 16, 16, 24),
            ),
            children: [
              if (jobs.isEmpty)
                Text(
                  t.jobsNone,
                  key: const ValueKey('running-none'),
                  style: theme.textTheme.bodyLarge?.copyWith(color: weak),
                ),
              for (final job in jobs)
                _card(
                  key: ValueKey(
                    'running-${job.kind.name}-${job.areaId ?? job.counterpart}',
                  ),
                  children: [
                    Text(
                      _what(t, job, widget.running.places.store),
                      style: theme.textTheme.titleMedium,
                    ),
                    if (_far(t, job) case final far?) Text(far),
                    if (job.since case final since?)
                      Text(
                        t.jobsSince(
                          clockText(
                            locale,
                            ClockTime(since.hour, since.minute),
                          ),
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(color: weak),
                      ),
                    if (job.kind == RunningKind.trashEmptying)
                      // One batch: there is nothing for Abort to stop.
                      ...const <Widget>[]
                    else if (job.stopping || job.pausing)
                      Text(
                        job.stopping ? t.jobsStopping : t.jobsPausing,
                        key: ValueKey(
                          job.stopping ? 'running-stopping' : 'running-pausing',
                        ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: weak,
                        ),
                      )
                    else ...[
                      if (job.paused)
                        Text(
                          t.jobsPaused,
                          key: const ValueKey('running-paused'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: weak,
                          ),
                        ),
                      if (_abortDoes(t, job) case final does?)
                        Text(
                          does,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: weak,
                          ),
                        ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (pausable(job.kind))
                            Spotlight(
                              id: 'running-pause',
                              on: identical(job, pauseFirst),
                              child: OutlinedButton(
                                key: ValueKey(
                                  job.paused
                                      ? 'running-resume'
                                      : 'running-pause',
                                ),
                                onPressed: () => job.paused
                                    ? widget.running.resume(job)
                                    : widget.running.pause(job),
                                child: ActionWords(
                                  job.paused
                                      ? Icons.play_circle_outline
                                      : Icons.pause_circle_outline,
                                  Text(job.paused ? t.jobsResume : t.jobsPause),
                                ),
                              ),
                            ),
                          OutlinedButton(
                            key: const ValueKey('running-abort'),
                            onPressed: () => widget.running.abort(job),
                            child: ActionWords(Icons.stop, Text(t.jobsAbort)),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              if (stopped.isNotEmpty) ...[
                const SizedBox(height: 24),
                Semantics(
                  header: true,
                  child: Text(
                    t.jobsStopped,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 12),
                for (final job in stopped)
                  _card(
                    children: [
                      Text(
                        _stoppedWhat(t, job, widget.running.places.store),
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(_said(t, job)),
                    ],
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Whether [job]'s row shows Pause or Resume now.
  static bool _offersPause(RunningJob job) =>
      pausable(job.kind) && !job.stopping && !job.pausing;

  /// One row of the page, as a card.
  Widget _card({Key? key, required List<Widget> children}) => Padding(
    key: key,
    padding: const EdgeInsets.only(bottom: 12),
    child: Embossed(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              child,
            ],
          ],
        ),
      ),
    ),
  );

  static String _importWhat(AppLocalizations t, ImportJob? job) =>
      switch ((job?.kind, job?.name)) {
        (ImportKind.keep, _) => t.importKeep,
        (ImportKind.people, null) => t.importContacts,
        (_, final name?) => t.jobsImport(name),
        _ => t.importFolder,
      };

  static String _areaWhat(AppLocalizations t, Area? area) =>
      t.jobsAreaDeletion(area == null ? '' : areaName(t, area));

  static String _what(AppLocalizations t, RunningJob job, Store store) =>
      switch (job.kind) {
        RunningKind.sync => switch (job.counterpart) {
          final id? => t.jobsSyncWith(syncCounterpart(t, store, id)),
          null => t.jobsSync,
        },
        RunningKind.import => _importWhat(t, job.import),
        RunningKind.transcripts => t.jobsTranscripts,
        RunningKind.photoTexts => t.jobsPhotoTexts,
        RunningKind.attachmentTexts => t.jobsAttachmentTexts,
        RunningKind.speechModel =>
          job.downloading ? t.jobsModelDownload : t.jobsModelCopy,
        RunningKind.areaDeletion => _areaWhat(t, job.area),
        RunningKind.trashEmptying => t.jobsTrashEmptying,
        RunningKind.mail => t.jobsMail,
      };

  /// How far [job] is, in words, when that is known.
  static String? _far(AppLocalizations t, RunningJob job) {
    final (done, of) = (job.done, job.of);
    if (done == null) return null;
    return switch (job.kind) {
      RunningKind.sync => null,
      RunningKind.import when of != null => t.importWritten(done, of),
      RunningKind.areaDeletion when of != null => t.areaDeleting(done, of),
      RunningKind.mail when of != null => t.jobsMailFetched(done, of),
      RunningKind.transcripts ||
      RunningKind.photoTexts ||
      RunningKind.attachmentTexts when of != null => t.jobsRead(done, of),
      RunningKind.speechModel => t.speechModelDownloading(
        _megabytes(done),
        of == null ? '?' : _megabytes(of),
      ),
      _ => null,
    };
  }

  static String _megabytes(int bytes) => '${(bytes / 1e6).round()}';

  /// What Abort does for [job], where it does more or less than stop at
  /// once.
  static String? _abortDoes(AppLocalizations t, RunningJob job) =>
      switch (job.kind) {
        RunningKind.sync => t.jobsSyncAbort,
        RunningKind.import => t.jobsImportAbort,
        RunningKind.transcripts ||
        RunningKind.photoTexts ||
        RunningKind.attachmentTexts => t.jobsReadAbort,
        RunningKind.speechModel || RunningKind.trashEmptying => null,
        RunningKind.areaDeletion => t.jobsAreaAbort,
        RunningKind.mail => t.jobsMailAbort,
      };

  static String _stoppedWhat(AppLocalizations t, StoppedJob job, Store store) =>
      switch (job.kind) {
        RunningKind.sync => switch (job.counterpart) {
          final id? => t.jobsSyncWith(syncCounterpart(t, store, id)),
          null => t.jobsSync,
        },
        RunningKind.import => _importWhat(t, job.import),
        RunningKind.transcripts => t.jobsTranscripts,
        RunningKind.photoTexts => t.jobsPhotoTexts,
        RunningKind.attachmentTexts => t.jobsAttachmentTexts,
        RunningKind.speechModel => t.jobsModelDownload,
        RunningKind.areaDeletion => _areaWhat(t, job.area),
        RunningKind.trashEmptying => t.jobsTrashEmptying,
        RunningKind.mail => t.jobsMail,
      };

  /// How [job] ended: "Stopped: 120 of 340 imported".
  static String _said(AppLocalizations t, StoppedJob job) => switch (job.kind) {
    RunningKind.sync => t.jobsSyncStopped,
    RunningKind.import => t.jobsImportStopped(job.done ?? 0, job.of ?? 0),
    RunningKind.transcripts ||
    RunningKind.photoTexts ||
    RunningKind.attachmentTexts => t.jobsReadStopped,
    RunningKind.speechModel => t.jobsModelStopped,
    RunningKind.areaDeletion => t.jobsAreaStopped(job.done ?? 0, job.of ?? 0),
    RunningKind.mail => t.jobsMailStopped(job.done ?? 0, job.of ?? 0),
    // Never stopped: Abort is not offered.
    RunningKind.trashEmptying => '',
  };
}

/// Who the sync with [id] is with, for its row on the page Running
/// (obf-1324): a paired Device by its name; the shared folder by each
/// Shared Area whose people changes travel with by the folder, and those
/// people, "Family: Anna, Ben", or by its own name without any.
String syncCounterpart(AppLocalizations t, Store store, String id) {
  if (id != AutoSync.folderId) {
    return store.pairedDevice(id)?.name ?? t.jobsSync;
  }
  final me = store.deviceId;
  final rows = <String>[];
  for (final area in Places(store).areas()) {
    final grants = store.grantsOf(area.id);
    if (grants == null) continue;
    final own = grants.personOf(me);
    final people = [
      for (final p in store.people(area.id))
        if (p.id != own && store.transportWith(p.id) == Transport.folder)
          profileDisplayName(t, store.personShown(p.id).name),
    ];
    if (people.isNotEmpty) {
      rows.add('${areaName(t, area)}: ${people.join(', ')}');
    }
  }
  return rows.isEmpty ? t.folderTitle : rows.join(' · ');
}
