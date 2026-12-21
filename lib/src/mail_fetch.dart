import 'package:flutter/widgets.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'import_run.dart';
import 'run_over.dart';

/// Makes the server a fetch of Mail talks to (obf-1323): IMAP or POP3
/// over TLS in the app ([imapMailServer]), a fake in tests.
typedef MailServers = MailServer Function();

/// The app's server: IMAP or POP3 as the Mailbox says (obf-1372), over
/// TLS, the certificate checked against the system's roots (ADR 0089).
MailServer imapMailServer() => TlsMailServer();

/// How long the background work's fetch may take, asked before each
/// Mail: iOS grants the work seconds, not minutes.
const mailInBackground = Duration(seconds: 25);

/// How long the background work's server waits to connect and for each
/// answer, so one that does not answer does not outlast [mailInBackground]
/// by much.
const mailBackgroundTimeout = Duration(seconds: 10);

/// The server of the background work: [imapMailServer] with the shorter
/// [mailBackgroundTimeout].
MailServer imapMailServerInBackground() =>
    TlsMailServer(timeout: mailBackgroundTimeout);

/// The background work's fetch (obf-1323): the Mails of the Mailbox into
/// Notes on [store], over a server [server] makes, for at most
/// [mailInBackground] on the store's clock; nothing without a Mailbox and
/// its password, and never a throw, as the work goes on with the rest.
Future<void> fetchMailInBackground(Store store, MailServers server) async {
  try {
    if (!(Mail(store).setup?.hasPassword ?? false)) return;
    await fetchMail(
      store,
      server(),
      deadline: store.clock().add(mailInBackground),
    );
  } on Object {
    // Not now: the next run, or the app opening, tries again.
  }
}

// Top-level, so what crosses into the isolate holds nothing but the
// server's maker and the store it is handed there.
LongWork<MailFetchSummary> _fetchWork(MailServers server) =>
    (store, _, progress, stop) =>
        fetchMail(store, server(), progress: progress, stop: stop);

/// A fetch under way, as the page Running shows it: since when, and
/// [done] of [of] Mails once the inbox was read.
class MailFetchRun {
  final DateTime since;
  final int? done;
  final int? of;

  /// Whether Abort was pressed and it stops before its next Mail.
  final bool stopping;

  const MailFetchRun({
    required this.since,
    this.done,
    this.of,
    this.stopping = false,
  });

  MailFetchRun _with({int? done, int? of, bool? stopping}) => MailFetchRun(
    since: since,
    done: done ?? this.done,
    of: of ?? this.of,
    stopping: stopping ?? this.stopping,
  );
}

/// How the last fetch while the app runs ended, and when: its [summary],
/// or none when the fetch itself failed.
typedef MailFetched = ({MailFetchSummary? summary, DateTime at});

/// The fetches of the Mailbox while the app runs (obf-1323, ADR 0089):
/// when the app opens and comes back, and by "Fetch now", each by
/// [runner] beside the app on [store], over a server [server] makes.
/// Never two at once: asked while one runs, it hands back that one.
/// Without a Mailbox and its password nothing runs and nothing is told.
/// Abort on the page Running stops it before its next Mail, the rest
/// staying in the Mailbox, and holds the fetches on opening until
/// "Fetch now" or the next start. It tells its listeners when a fetch
/// starts, moves on and ends.
class MailFetcher extends ChangeNotifier {
  final Store store;
  final JobRunner runner;
  final MailServers server;

  /// The wall clock "Since 14:32" and the last fetch are read on.
  final DateTime Function() clock;

  MailFetcher({
    required this.store,
    required this.runner,
    this.server = imapMailServer,
    this.clock = DateTime.now,
  });

  MailFetchRun? _run;
  MailFetched? _last;
  Future<MailFetchSummary?>? _going;
  JobStop? _stop;
  ({int done, int of})? _stopped;
  var _held = false;
  var _disposed = false;

  /// The fetch under way, or null.
  MailFetchRun? get run => _run;

  /// Whether a fetch is under way.
  bool get running => _run != null;

  /// How the last fetch while the app runs ended; null before the first.
  MailFetched? get last => _last;

  /// How far the fetch Abort stopped came, once, for the page Running.
  ({int done, int of})? takeStopped() {
    final stopped = _stopped;
    _stopped = null;
    return stopped;
  }

  /// Fetches now: on opening the app, or [byHand] by "Fetch now", which
  /// ends a hold Abort began. Hands back what it did; null where nothing
  /// ran: no Mailbox with a password, held, or the run of the app over.
  /// By hand without a Mailbox, that is kept as the last fetch's
  /// [MailProblem.notSetUp].
  Future<MailFetchSummary?> fetch({bool byHand = false}) {
    if (_going case final going?) return going;
    if (_disposed || runOver(store)) return Future.value();
    if (byHand) _held = false;
    if (_held) return Future.value();
    if (!(Mail(store).setup?.hasPassword ?? false)) {
      if (!byHand) return Future.value();
      const summary = MailFetchSummary(problem: MailProblem.notSetUp);
      _tell(() => _last = (summary: summary, at: clock()));
      return Future.value(summary);
    }
    final going = _fetch();
    _going = going;
    return going.whenComplete(() => _going = null);
  }

  Future<MailFetchSummary?> _fetch() async {
    final stop = JobStop();
    _stop = stop;
    _tell(() => _run = MailFetchRun(since: clock()));
    MailFetchSummary? summary;
    try {
      final fetched = await runner.run<MailFetchSummary>(
        store,
        _fetchWork(server),
        (done, of) => _tell(() => _run = _run?._with(done: done, of: of)),
        stop,
      );
      summary = fetched;
      if (fetched.stopped && stop.raised) {
        _stopped = (done: _run?.done ?? 0, of: _run?.of ?? 0);
      }
      return fetched;
    } on Object {
      // A Restart closed the store meanwhile, or the job's isolate
      // failed: the Mails stay in the Mailbox for the next fetch.
      return null;
    } finally {
      stop.clear();
      _stop = null;
      _tell(() {
        _run = null;
        _last = (summary: summary, at: clock());
      });
    }
  }

  /// Stops the fetch under way before its next Mail, and holds the
  /// fetches on opening until "Fetch now" or the next start.
  void abort() {
    final stop = _stop;
    if (stop == null) return;
    _held = true;
    stop.raise();
    _tell(() => _run = _run?._with(stopping: true));
  }

  void _tell(void Function() change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stop?.raise();
    super.dispose();
  }
}

/// Hands the app's [MailFetcher] down to the Mailbox page, the bar's
/// activity icon and the page Running.
class MailFetchScope extends InheritedWidget {
  final MailFetcher fetcher;

  const MailFetchScope({
    super.key,
    required this.fetcher,
    required super.child,
  });

  /// The app's [MailFetcher], or null where there is none; read once, so
  /// it does not listen.
  static MailFetcher? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MailFetchScope>()?.fetcher;

  @override
  bool updateShouldNotify(MailFetchScope oldWidget) =>
      fetcher != oldWidget.fetcher;
}
