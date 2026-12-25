import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'alarm_sync.dart';
import 'folder_platform.dart';
import 'mail_fetch.dart';
import 'sync_platform.dart';
import 'sync_runner.dart';

/// How an automatic sync with a paired Device is run; the app passes
/// [quickPairedSync], tests a fake.
typedef PairedJoin = Future<SyncResult> Function(
  Store store,
  PairedDevice device, {
  required String host,
  required int port,
  required String name,
  void Function()? moving,
});

/// The core's [pairedSync], giving up soon on a Device that does not
/// answer: it is tried again later anyway. With [legacy], Legacy copies
/// go both ways after the session (ADR 0066).
Future<SyncResult> quickPairedSync(
  Store store,
  PairedDevice device, {
  required String host,
  required int port,
  required String name,
  LegacyDirs? legacy,
  void Function()? moving,
}) => pairedSync(
  store,
  device,
  host: host,
  port: port,
  name: name,
  timeout: const Duration(seconds: 5),
  legacy: legacy,
  moving: moving,
);

/// [quickPairedSync] with [legacy]. A top-level function, so the join it
/// makes holds nothing but [legacy] when it crosses into the sync's
/// isolate.
PairedJoin pairedJoinWith(LegacyDirs? legacy) =>
    (store, device, {required host, required port, required name, moving}) =>
        quickPairedSync(
          store,
          device,
          host: host,
          port: port,
          name: name,
          legacy: legacy,
          moving: moving,
        );

/// Where Legacy copies lie in the app's directory [dir] (ADR 0066), made
/// when missing; none when they cannot be made: Backups and syncs go on
/// without them.
LegacyDirs? legacyDirsOf(Directory dir) {
  try {
    return legacyDirsIn(dir.path);
  } on FileSystemException {
    return null;
  }
}

/// This Device's paired host as automatic sync runs it: where it
/// answers, and the way to stop it. The app wraps the core's
/// [PairedHost], tests a fake.
abstract interface class PairedHosting {
  int get port;
  Future<void> stop();
}

/// How the paired host is started; the app passes [startPairedHosting],
/// tests a fake. A joiner's `/sync` merges where [merging] says, else on
/// [store] here.
typedef StartPairedHost = Future<PairedHosting> Function(
  Store store, {
  required String name,
  required void Function(SyncSession session) onSession,
  PairedMerge? merging,
});

/// The core's [PairedHost] on every IPv4 address of this Device, with
/// [legacy] handing Legacy copies over both ways (ADR 0066).
Future<PairedHosting> startPairedHosting(
  Store store, {
  required String name,
  required void Function(SyncSession session) onSession,
  PairedMerge? merging,
  LegacyDirs? legacy,
}) async => _PairedHosting(
  await PairedHost.start(
    store,
    name: name,
    onSession: onSession,
    merging: merging,
    legacy: legacy,
  ),
);

/// [startPairedHosting] with [legacy].
StartPairedHost pairedHostingWith(LegacyDirs? legacy) =>
    (store, {required name, required onSession, merging}) => startPairedHosting(
      store,
      name: name,
      onSession: onSession,
      merging: merging,
      legacy: legacy,
    );

class _PairedHosting implements PairedHosting {
  final PairedHost _host;

  _PairedHosting(this._host);

  @override
  int get port => _host.port;

  @override
  Future<void> stop() => _host.stop();
}

/// How long a sync the periodic work started hosts and looks for paired
/// Devices (ADR 0003): long enough for another phone's run to meet it,
/// well within the ten minutes Android gives the work.
const hostWindow = Duration(minutes: 2);

/// How often, within [hostWindow], the paired Devices not synced yet are
/// tried again.
const retryEvery = Duration(seconds: 15);

/// How long after its last sync, either way round, a paired Device
/// counts as reachable although discovery did not hear of it (obf-1298):
/// one reached only at its address by hand syncs each minute.
const reachWindow = Duration(minutes: 2);

/// Automatic sync while the app is open (ADR 0003, obf-1365): one round
/// a minute ([AutoSyncSchedule]) through the shared folder and, on a
/// local network, with every paired Device that syncs on its own and
/// that discovery found there; never at an address on the off chance
/// that the Device is there. Eventual, not real time: the app showing, a
/// Device showing up or a change made here starts no sync. One
/// sync at a time; failures stay quiet, the next try comes anyway, except
/// one that needs an update of the app here or there: that one is
/// announced once (ADR 0019). While some paired Device syncs on its own,
/// this Device hosts for them too ([host]) and says so on the network,
/// while the app shows and, when the periodic work comes due while the
/// app is out of sight, for [hostWindow]. Tells its listeners when a sync brought
/// Conflicts or needs an update, or a background sync did while the app
/// was closed, for the announcement at the top. The folder rounds, the
/// joins and the merges of the paired host run where [runner] runs them,
/// in the app an isolate of their own (#225); [syncing] says while a
/// folder round or a join does. The Sync page asks it whether a paired
/// Device is reachable and has it sync one now ([syncNow], obf-1298), in
/// turn with the automatic joins.
class AutoSync extends ChangeNotifier {
  final Store store;
  final SyncPlatform platform;
  final PairedJoin join;

  /// The shared folder, when one is chosen.
  final FolderPlatform folders;

  /// The shared folder's place among the Devices of the schedule.
  static const folderId = '\u0000folder';

  /// The name this Device goes by in a sync.
  final Future<String> Function() deviceName;

  /// The wall clock the schedule runs on.
  final DateTime Function() clock;

  /// Where a Backup is written before it goes into its folder; without
  /// one, the weekly Backup waits for the background work.
  final String? workDir;

  /// Where the Legacy copy of each Backup goes (ADR 0066), and the copies
  /// this Device holds; none without them.
  final LegacyDirs? legacy;

  /// Starts the paired host; without one, this Device only joins.
  final StartPairedHost? host;

  /// Where the folder rounds, the joins and the paired host's merges
  /// run; on [store] in its isolate, with [folders] and [join], unless
  /// the app hands in another.
  late final SyncRunner runner;

  /// Whether a folder round or a join of this Device runs now (#225).
  final syncing = ValueNotifier<bool>(false);
  var _working = 0;

  /// Who the syncs running now are with (obf-1324): the paired Devices'
  /// ids and [folderId] for the shared folder, each with since when it
  /// syncs, in the order they started. A join counts once entries move
  /// (obf-1368), not while it only reaches the Device or finds nothing to
  /// exchange. Tells its listeners when one
  /// starts or ends.
  final syncingWith = ValueNotifier<List<({String id, DateTime since})>>(
    const [],
  );
  final _with = <String, ({int count, DateTime since})>{};

  /// The counterparts Pause on the page Running holds (obf-1325): no
  /// sync with them starts until [resume], a sync by hand or the next
  /// start. A paired Device's id or [folderId].
  Set<String> get held => Set.unmodifiable(_held);
  final _held = <String>{};

  /// The counterparts Abort on the page Running stopped (obf-1325): no
  /// sync with them starts until a sync by hand or the next start.
  Set<String> get stopped => Set.unmodifiable(_stopped);
  final _stopped = <String>{};

  /// Whether no sync with [id] may start on its own now.
  bool _off(String id) => _held.contains(id) || _stopped.contains(id);

  final _schedule = AutoSyncSchedule();

  /// Where discovery last heard each Device.
  final _found = <String, FoundHost>{};

  /// When discovery heard each paired Device since the app last showed,
  /// and when a join of each last reached it at no address (obf-1298).
  final _heard = <String, DateTime>{};
  final _missed = <String, DateTime>{};

  /// The paired Devices Sync now asked for, until their join ended.
  final _asked = <String>{};

  /// Counts each change of what the Sync page's paired Devices show
  /// (obf-1298): one heard of or missed, a Sync now asked or ended.
  final paired = ValueNotifier<int>(0);
  final _subscriptions = <StreamSubscription<void>>[];
  Timer? _timer;
  var _running = false;
  var _open = false;
  var _disposed = false;

  /// The paired host while it runs, and the changes to it, one at a time.
  PairedHosting? _hosting;
  Future<void> _hostQueue = Future.value();

  /// Whether the periodic work's window runs while the app is out of
  /// sight, and the Devices synced within it.
  var _window = false;
  final _synced = <String>{};

  /// Conflicts brought since the announcement last took them.
  var _conflicts = 0;

  /// Syncs that need an update, not announced yet ([UpdateNotices]).
  final _updates = <(String, UpdateNeeded)>[];

  AutoSync({
    required this.store,
    required this.platform,
    required this.deviceName,
    this.join = quickPairedSync,
    this.folders = const NoFolders(),
    this.clock = DateTime.now,
    this.workDir,
    this.legacy,
    this.host,
    SyncRunner? runner,
  }) {
    this.runner = runner ?? InlineSyncRunner(folders: folders, joining: join);
    _subscriptions
      ..add(platform.found.listen(_hostFound))
      ..add(platform.wanted.listen((_) => _wanted()));
  }

  int _ownSeq() => store.versionVector()[store.deviceId] ?? 0;

  /// Where discovery last heard the paired Device [id], if it did: the
  /// first address a question to the desktop tries (#267).
  PairedAddress? foundAt(String id) => switch (_found[id]) {
    final found? => (host: found.host, port: found.port),
    null => null,
  };

  /// Whether the paired [device] is reachable now (obf-1298): it synced
  /// with this Device within [reachWindow], either way round, or
  /// discovery heard of it since the app showed and no join missed it
  /// after that.
  bool reachable(PairedDevice device) {
    if (store.clock().difference(device.lastSync) < reachWindow) return true;
    final heard = _heard[device.id];
    final missed = _missed[device.id];
    return heard != null && (missed == null || heard.isAfter(missed));
  }

  /// Whether Sync now asked for the paired Device [id] and its join has
  /// not ended yet.
  bool asked(String id) => _asked.contains(id);

  /// Sync now on a paired Device's row (obf-1298): joins the Device [id]
  /// that hosts at once, its switch on or off, after a join under way
  /// and before the next automatic one; a pause Abort began ends, as
  /// with every sync by hand.
  void syncNow(String id) {
    if (_disposed || _asked.contains(id)) return;
    _let(id);
    _asked.add(id);
    paired.value++;
    unawaited(_run());
  }

  /// The counterparts synced on their own, without those held or
  /// stopped on the page Running (obf-1325).
  List<String> get _devices => [
    for (final device in store.autoSyncDevices())
      if (!_off(device.id)) device.id,
    if (store.syncFolder != null && !_off(folderId)) folderId,
  ];

  /// This Device's own entries as of the last folder round that went
  /// through: leaving the app writes the folder only when there are more.
  int? _folderOwn;

  /// Folder syncs one after the other, never two at once.
  Future<void> _folderQueue = Future.value();

  /// Syncs through the shared folder now, after one still running; null
  /// without a folder or when it could not be reached.
  Future<FolderSyncResult?> syncFolder() {
    final setting = store.syncFolder;
    if (setting == null || _disposed) return Future.value();
    final own = _ownSeq();
    final run = _folderQueue.then(
      (_) => _work(folderId, () => runner.folder(store, setting)),
    );
    _folderQueue = run.then((_) {}, onError: (Object _) {});
    return run.then((result) {
      if (result == null || _disposed) return result;
      _folderOwn = own;
      _takeUpdates();
      if (result.conflicts.isNotEmpty) {
        _conflicts += result.conflicts.length;
        notifyListeners();
      }
      return result;
    });
  }

  /// The Backup being written, while one is.
  Future<void>? _backingUp;

  /// Writes the weekly Backup when it is due (ADR 0016): the background
  /// work does not run while the app shows. One at a time: while one is
  /// written, that one is waited for. A failure is kept for the Backups
  /// page and tried again next time.
  Future<void> backUpWhenDue() {
    final work = workDir;
    if (work == null || _disposed) return Future.value();
    if (_backingUp case final running?) return running;
    final run = openAutoBackup(folders)
        .then(
          // Stopped meanwhile, its store may be closed (obf-1059).
          (auto) => _disposed
              ? null
              : backUpIfDue(
                  store,
                  folders.openBackups,
                  work,
                  autoBackup: auto,
                  legacyDir: legacy?.own,
                ),
        )
        .then(
          (_) {},
          // Kept as the Backups page's status.
          onError: (Object _) {},
        );
    _backingUp = run;
    return run.whenComplete(() {
      if (identical(_backingUp, run)) _backingUp = null;
    });
  }

  /// The app shows: discovery runs, the rounds go on each minute (none
  /// at once, obf-1365), a Backup due is written, and what a background
  /// sync brought is announced.
  void shown() {
    if (_disposed) return;
    _open = true;
    devicesChanged();
    unawaited(backUpWhenDue());
    unawaited(platform.startDiscovery());
    if (store.conflictsArrived) {
      store.conflictsArrived = false;
      _conflicts++;
      notifyListeners();
    }
    _takeUpdates();
    _schedule.shown(clock());
    _arm();
  }

  /// The app leaves (obf-1366): what changed here goes into the shared
  /// folder, once, and no paired Device is tried, as it may well not be
  /// there; then everything rests until the periodic work or the next
  /// [shown].
  void hidden() {
    if (_disposed) return;
    _open = false;
    _timer?.cancel();
    unawaited(platform.stopDiscovery());
    // Discovery hears every Device again when it starts again.
    _heard.clear();
    _host();
    if (_ownSeq() != _folderOwn && !_off(folderId)) {
      unawaited(syncFolder().then((_) {}, onError: (Object _) {}));
    }
  }

  /// The paired Devices or their switches changed, or the Backups', or
  /// the Mailbox (obf-1323): the periodic work runs while one syncs on
  /// its own, Backups are written weekly or a Mailbox with its password
  /// is set up, and needs no network for a folder.
  void devicesChanged() {
    if (_disposed) return;
    final backups = store.backupsScheduled;
    final mail = Mail(store).setup?.hasPassword ?? false;
    unawaited(
      platform.setBackground(
        _devices.isNotEmpty || backups || mail,
        folder: store.syncFolder != null || backups,
      ),
    );
    _host();
    _arm();
  }

  /// Starts or stops the paired host as wanted now: while the app shows
  /// or the periodic work's window runs, some paired Device syncs on its
  /// own, and this Device is on a local network. A host that does not
  /// start is tried again on the next occasion.
  void _host() {
    if (host == null) return;
    _hostQueue = _hostQueue
        .then((_) => _applyHost())
        .then((_) {}, onError: (Object _) {});
  }

  Future<void> _applyHost() async {
    final start = host;
    final want =
        start != null &&
        !_disposed &&
        (_open || (_window && platform.hostsOutOfSight)) &&
        store.autoSyncWanted &&
        await platform.onLocalNetwork();
    final running = _hosting;
    if (running != null) {
      if (want) return;
      _hosting = null;
      await platform.unadvertise();
      await running.stop();
      return;
    }
    if (!want) return;
    final name = await deviceName();
    final started = await start(
      store,
      name: name,
      onSession: _hostSession,
      // A joiner's entries merge where the joins do (#225); paused on
      // the page Running (obf-1078), it comes back later on its own.
      merging: (request) => _off(request.headers[deviceHeader] ?? '')
          ? Future.value((const HostResponse.status(503), null))
          : runner.host(store, request, name: name),
    );
    if (_disposed) {
      await started.stop();
      return;
    }
    _hosting = started;
    await platform.advertise(device: store.deviceId, port: started.port);
  }

  /// A paired Device synced with this one's host.
  void _hostSession(SyncSession session) {
    if (_disposed) return;
    _synced.add(session.peer);
    paired.value++;
    if (session.conflicts.isNotEmpty) {
      _conflicts += session.conflicts.length;
      notifyListeners();
    }
  }

  /// The periodic work came due. While the app shows, the rounds each
  /// minute do its work; out of sight, this Device hosts and looks for
  /// [hostWindow], or until every Device that syncs on its own synced,
  /// the work keeping the app running meanwhile, joining the ones
  /// discovery finds. Where the platform does not host out of sight (the
  /// iPhone, #240), one round runs, without hosting. Then the work hears
  /// it is over.
  void _wanted() {
    if (_disposed) return;
    if (_open || _window) {
      unawaited(platform.finished());
      return;
    }
    unawaited(_hostWindow());
  }

  Future<void> _hostWindow() async {
    _window = true;
    _synced.clear();
    _host();
    unawaited(platform.startDiscovery());
    _round();
    final out = platform.hostsOutOfSight;
    final until = clock().add(out ? hostWindow : Duration.zero);
    var retry = clock().add(retryEvery);
    while (!_disposed && !_open && clock().isBefore(until) && !_allSynced()) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (_disposed || !clock().isAfter(retry)) continue;
      retry = clock().add(retryEvery);
      _devicesDue = true;
      unawaited(_run());
    }
    // Without a window, the one round has to end before the work does.
    while (!out && _running && !_disposed) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    _window = false;
    if (_disposed) return;
    if (!_open) unawaited(platform.stopDiscovery());
    _host();
    unawaited(platform.finished());
  }

  /// Whether every paired Device that syncs on its own synced within the
  /// window, either way round.
  bool _allSynced() => store.pairedDevices().every(
    (d) => !store.autoSyncOn(d.id) || _synced.contains(d.id),
  );

  /// How many Conflicts syncs brought since last asked; taking them
  /// clears them.
  int takeConflicts() {
    final count = _conflicts;
    _conflicts = 0;
    return count;
  }

  /// The syncs that need an update since last asked, by the Device synced
  /// with or the shared folder; taking them clears them.
  List<(String source, UpdateNeeded where)> takeUpdates() {
    final updates = List.of(_updates);
    _updates.clear();
    return updates;
  }

  /// Takes the update notices not announced yet, and tells the listeners
  /// when there are any.
  void _takeUpdates() {
    if (_disposed) return;
    final fresh = store.takeUpdateNotices();
    if (fresh.isEmpty) return;
    _updates.addAll(fresh);
    notifyListeners();
  }

  /// A round now, through the folder and with the Devices found: asked
  /// for by hand (Resume, a sync by hand) or by the periodic work.
  void _round() {
    if (_disposed) return;
    _folderDue = true;
    _devicesDue = true;
    unawaited(_run());
  }

  /// Discovery heard a paired Device: joined at the next round, where it
  /// was heard (obf-1365), not at once.
  void _hostFound(FoundHost host) {
    if (_disposed || store.pairedDevice(host.device) == null) return;
    _found[host.device] = host;
    _heard[host.device] = clock();
    paired.value++;
  }

  /// Pause on the page Running (obf-1325): a folder round or a join
  /// with [id] under way cannot be cut in the middle and ends; after
  /// it, none starts on its own, and the paired Device [id] asking to
  /// sync is told to come back later, until [resume], a sync by hand or
  /// the next start.
  void pause(String id) => _hold(_held, id);

  /// Abort on the page Running (obf-1325): as [pause], but no [resume];
  /// only a sync by hand or the next start syncs with [id] again.
  void abort(String id) {
    _held.remove(id);
    _hold(_stopped, id);
  }

  void _hold(Set<String> into, String id) {
    if (_disposed || !into.add(id)) return;
    _arm();
    // A Sync now not begun yet is let go (obf-1298).
    if (_asked.remove(id)) paired.value++;
    notifyListeners();
  }

  /// Ends the pause [pause] began for [id], syncing with it at once.
  void resume(String id) {
    if (_disposed || !_held.remove(id)) return;
    notifyListeners();
    _round();
  }

  /// A sync by hand with [id] ends its pause and its stop.
  void _let(String id) {
    if (_held.remove(id) | _stopped.remove(id)) notifyListeners();
  }

  /// A sync by hand, such as Pairing, ends every pause and stop on the
  /// page Running, syncing every counterpart at once.
  void goOn() {
    if (_disposed || (_held.isEmpty && _stopped.isEmpty)) return;
    _held.clear();
    _stopped.clear();
    notifyListeners();
    _round();
  }

  /// Whether a round through the folder, and with the Devices found, is
  /// due: the minute came, or the periodic work or a tap asked for one.
  var _folderDue = false;
  var _devicesDue = false;

  /// Sets the timer for the next round, while the app shows.
  void _arm() {
    _timer?.cancel();
    if (!_open || _disposed || _running) return;
    final next = _schedule.next;
    if (next == null) return;
    // Never longer than a round, whatever the wall clock did meanwhile.
    final until = next.difference(clock());
    final wait = until > AutoSyncSchedule.every
        ? AutoSyncSchedule.every
        : until;
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () {
      // A timer may come a little before the clock says.
      final now = clock();
      if (_disposed || !_schedule.take(now.isBefore(next) ? next : now)) {
        return;
      }
      _round();
    });
  }

  /// The paired Devices a round joins (obf-1365): on a local network
  /// only, those that sync on their own, not held, and heard by discovery
  /// since it started.
  Future<List<PairedDevice>> _foundDevices() async {
    final heard = [
      for (final d in store.autoSyncDevices())
        if (!_off(d.id) && _heard.containsKey(d.id) && _found[d.id] != null) d,
    ];
    if (heard.isEmpty || !await platform.onLocalNetwork()) return const [];
    return heard;
  }

  Future<void> _run() async {
    if (_running || _disposed) return;
    _running = true;
    try {
      while (!_disposed) {
        // Sync now first (obf-1298): only a Device that hosts can be
        // joined; an ask for any other ends here.
        final asked = [
          for (final d in store.pairedDevices())
            if (_asked.contains(d.id) && d.fingerprint.length == 64) d,
        ];
        if (_asked.length != asked.length) {
          _asked.retainAll(asked.map((d) => d.id));
          paired.value++;
        }
        final folder = _folderDue;
        final devices = _devicesDue;
        _folderDue = false;
        _devicesDue = false;
        if (!folder && !devices && asked.isEmpty) break;
        if (folder && store.syncFolder != null && !_off(folderId)) {
          try {
            await syncFolder();
          } on Object {
            // Not now: tried again in the next round.
          }
        }
        final found = devices ? await _foundDevices() : const <PairedDevice>[];
        final joins = [
          for (final d in asked) (d, true),
          for (final d in found)
            if (!_asked.contains(d.id)) (d, false),
        ];
        if (joins.isEmpty) continue;
        final name = await deviceName();
        for (final (device, byHand) in joins) {
          if (_disposed) return;
          // Held meanwhile (obf-1325): it waits.
          if (!byHand && _off(device.id)) continue;
          await _join(device, name, byHand: byHand);
          if (_disposed) return;
          if (_asked.remove(device.id)) paired.value++;
        }
      }
    } finally {
      _running = false;
      _arm();
    }
  }

  /// Joins the paired [device] as this Device named [name]. Sync now
  /// ([byHand]) tries each of its addresses in turn until one answers:
  /// where discovery found it, else its address by hand, else where it
  /// was last (#267); one that answered at none is missed (obf-1298), one
  /// that answered and refused is not. A round joins it only where
  /// discovery found it (obf-1365); not answering there, it is forgotten
  /// until discovery hears it again.
  Future<void> _join(
    PairedDevice device,
    String name, {
    required bool byHand,
  }) async {
    var answered = false;
    final found = _found[device.id];
    final at = found == null ? null : (host: found.host, port: found.port);
    final addresses = byHand ? store.pairedAddresses(device, found: at) : [?at];
    for (final at in addresses) {
      try {
        // On the page Running only while entries move (obf-1368).
        var moving = false;
        // A word from the isolate that comes after the end is late.
        var done = false;
        final SyncResult result;
        try {
          result = await runner.join(
            store,
            device,
            host: at.host,
            port: at.port,
            name: name,
            moving: () {
              if (moving || done || _disposed) return;
              moving = true;
              _begin(device.id);
            },
          );
        } finally {
          done = true;
          if (moving) _end(device.id);
        }
        _synced.add(device.id);
        if (!_disposed) paired.value++;
        if (result.session.conflicts.isNotEmpty && !_disposed) {
          _conflicts += result.session.conflicts.length;
          notifyListeners();
        }
        return;
      } on SyncException catch (e) {
        // Stopped meanwhile, its store may be closed (obf-1059).
        if (_disposed) return;
        if (e.failure != SyncFailure.unreachable) answered = true;
        // An update is needed: announced once, tried again all the
        // same.
        _noteUpdate(store, device.id, e);
        _takeUpdates();
        if (e.needsUpdate) return;
      } on Object {
        // Not there, or not now: the next address, or the next
        // occasion.
      }
    }
    if (_disposed || answered) return;
    _missed[device.id] = clock();
    if (!byHand) {
      _found.remove(device.id);
      _heard.remove(device.id);
    }
    paired.value++;
  }

  /// Runs [job], a sync with [id], [syncing] and [syncingWith]
  /// meanwhile.
  Future<T> _work<T>(String id, Future<T> Function() job) async {
    _begin(id);
    try {
      return await job();
    } finally {
      _end(id);
    }
  }

  /// A sync with [id] moves data from now on: [syncing] and
  /// [syncingWith] say so, since now.
  void _begin(String id) {
    _working++;
    final at = _with[id];
    _with[id] = (count: (at?.count ?? 0) + 1, since: at?.since ?? clock());
    if (!_disposed) {
      syncing.value = true;
      _tellWith();
    }
  }

  /// The sync with [id] [_begin] announced ended.
  void _end(String id) {
    _working--;
    final at = _with[id];
    if (at != null && at.count > 1) {
      _with[id] = (count: at.count - 1, since: at.since);
    } else {
      _with.remove(id);
    }
    if (!_disposed) {
      _tellWith();
      if (_working == 0) syncing.value = false;
    }
  }

  void _tellWith() => syncingWith.value = List.unmodifiable([
    for (final MapEntry(:key, :value) in _with.entries)
      (id: key, since: value.since),
  ]);

  @override
  void dispose() {
    _disposed = true;
    syncing.dispose();
    syncingWith.dispose();
    paired.dispose();
    _timer?.cancel();
    if (_hosting case final running?) {
      _hosting = null;
      unawaited(platform.unadvertise());
      unawaited(running.stop());
    }
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}

/// One background sync, as the platform's periodic work runs it while
/// the app is closed: what was tapped on notifications meanwhile is
/// applied first, so a Done here goes out with it; on a local network,
/// while some paired Device syncs on its own, this Device hosts for them
/// ([host]) and says so on the network, and every paired Device it can
/// join is looked for for [look] and synced where it answers, again
/// every [retryEvery], for [window] or until every one synced, either
/// way round; then the shared folder, wherever the
/// Device is; Conflicts they brought are kept to be announced when the
/// app opens; and the alarms are armed anew, so a Done on another Device
/// silences the alarm here. A weekly Backup due is written through
/// [workDir] (ADR 0016), its Legacy copy into [legacy] (ADR 0066). The
/// Mailbox is fetched over a server [mail] makes, for a short while
/// ([fetchMailInBackground], obf-1323); not without one.
/// [alarms] has its texts already. Where the
/// platform does not host out of sight (the iPhone, #240), nothing is
/// hosted and the paired Devices are tried once: iOS grants seconds.
Future<void> backgroundSync({
  required Store store,
  required SyncPlatform platform,
  required AlarmSync alarms,
  required String name,
  PairedJoin join = quickPairedSync,
  FolderPlatform folders = const NoFolders(),
  Duration look = const Duration(seconds: 8),
  StartPairedHost? host,
  Duration window = hostWindow,
  DateTime Function() clock = DateTime.now,
  String? workDir,
  LegacyDirs? legacy,
  MailServers? mail,
}) async {
  await alarms.refresh();
  final out = platform.hostsOutOfSight;
  if (store.autoSyncWanted && await platform.onLocalNetwork()) {
    await _lanInBackground(
      store,
      platform,
      name,
      join,
      look,
      out ? host : null,
      clock().add(out ? window : Duration.zero),
      clock,
    );
  }
  if (store.syncFolder case final folder?) {
    try {
      final result = await folderRound(store, folders.open(folder));
      if (result != null && result.conflicts.isNotEmpty) {
        store.conflictsArrived = true;
      }
    } on Object {
      // Not now: the next run tries again.
    }
  }
  if (mail != null) await fetchMailInBackground(store, mail);
  if (workDir != null) {
    try {
      await backUpIfDue(
        store,
        folders.openBackups,
        workDir,
        autoBackup: await openAutoBackup(folders),
        legacyDir: legacy?.own,
      );
    } on Object {
      // Kept as the Backups page's status; the next run tries again.
    }
  }
  await alarms.refresh();
  await alarms.settle();
}

Future<void> _lanInBackground(
  Store store,
  SyncPlatform platform,
  String name,
  PairedJoin join,
  Duration look,
  StartPairedHost? host,
  DateTime until,
  DateTime Function() clock,
) async {
  final synced = <String>{};
  void took(SyncSession session) {
    if (session.conflicts.isNotEmpty) store.conflictsArrived = true;
  }

  PairedHosting? hosting;
  if (host != null) {
    try {
      hosting = await host(
        store,
        name: name,
        onSession: (session) {
          synced.add(session.peer);
          took(session);
        },
      );
      await platform.advertise(device: store.deviceId, port: hosting.port);
    } on Object {
      // Not hosting this time: joining still works.
    }
  }
  try {
    while (true) {
      final devices = [
        for (final d in store.autoSyncDevices())
          if (!synced.contains(d.id)) d,
      ];
      if (devices.isNotEmpty) {
        final found = {
          for (final f in await platform.discover(look)) f.device: f,
        };
        for (final device in devices) {
          // Only where mDNS found it, never on the off chance at an
          // address where it was (obf-1365).
          final seen = found[device.id];
          final addresses = [
            if (seen != null) (host: seen.host, port: seen.port),
          ];
          for (final at in addresses) {
            try {
              final result = await join(
                store,
                device,
                host: at.host,
                port: at.port,
                name: name,
              );
              synced.add(device.id);
              took(result.session);
              break;
            } on SyncException catch (e) {
              // Kept to be announced when the app opens.
              _noteUpdate(store, device.id, e);
              if (e.needsUpdate) break;
            } on Object {
              // Not there now: the next address, tried again within the
              // window, or next run.
            }
          }
        }
      }
      final all = store.pairedDevices().every(
        (d) => !store.autoSyncOn(d.id) || synced.contains(d.id),
      );
      if (all || !clock().isBefore(until)) break;
      await Future<void>.delayed(retryEvery);
    }
  } finally {
    if (hosting != null) {
      await platform.unadvertise();
      await hosting.stop();
    }
  }
}

/// Keeps that a sync with [device] needs an update, when [e] says so.
void _noteUpdate(Store store, String device, SyncException e) {
  if (!e.needsUpdate) return;
  store.noteUpdateNeeded(
    device,
    e.failure == SyncFailure.updateHere
        ? UpdateNeeded.here
        : UpdateNeeded.there,
  );
}

/// Hands the app's [AutoSync] down to the Sync page.
class AutoSyncScope extends InheritedWidget {
  final AutoSync sync;

  const AutoSyncScope({super.key, required this.sync, required super.child});

  /// The app's [AutoSync], or null where there is none; read once, so it
  /// does not listen.
  static AutoSync? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AutoSyncScope>()?.sync;

  @override
  bool updateShouldNotify(AutoSyncScope oldWidget) => sync != oldWidget.sync;
}
