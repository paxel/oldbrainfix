import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announcements.dart';
import 'failure_dialog.dart';
import 'host_screen.dart' show QrPainter;
import 'l10n.dart';
import 'login_secrets.dart';
import 'page_bar.dart';
import 'pairing_platform.dart';
import 'photo_platform.dart';
import 'pictograms.dart';
import 'profile_card.dart' show profileCardQr;
import 'routine_editor_screen.dart' show deviceWallClock;
import 'system_bars.dart';

/// Apps nearby (obf-1033, ADR 0085): "Take from an app nearby" on the
/// Imports page shows a QR code another app on the same local network
/// scans, asks about an app it does not know as a popup, and counts the
/// records that come into Unsorted; "Send to an app nearby…" beside
/// "Export as AXT file…" scans the other app's code and sends the Notes
/// as an AXT file would.

/// What the take page needs of [AxtNearbyTake], so a test or a guide
/// frame can stand in for the network.
abstract interface class NearbyTaking {
  String get code;
  int get taken;
  Stream<AxtNearbyEvent> get events;
  Future<void> accept(int connection);
  Future<void> decline(int connection);
  Future<void> close();
}

/// Opens listening for apps nearby on [store].
typedef NearbyOpen = Future<NearbyTaking> Function(Store store);

/// Listens with the core on every IPv4 address of the phone.
Future<NearbyTaking> openNearbyTake(Store store) async =>
    _LiveTake(await AxtNearbyTake.open(store, wallClock: deviceWallClock));

final class _LiveTake implements NearbyTaking {
  final AxtNearbyTake _take;

  _LiveTake(this._take);

  @override
  String get code => _take.code;

  @override
  int get taken => _take.taken;

  @override
  Stream<AxtNearbyEvent> get events => _take.events;

  @override
  Future<void> accept(int connection) => _take.accept(connection);

  @override
  Future<void> decline(int connection) => _take.decline(connection);

  @override
  Future<void> close() => _take.close();
}

/// The page "Take from an app nearby": the code while it is open, one
/// line on what to do with it, and how many records came in. An app
/// the library does not know is asked about as a popup, its name and
/// key with Accept and Decline; leaving the popup declines (UI laws: a
/// question another Device waits on). Leaving the page ends listening.
class NearbyTakeScreen extends StatefulWidget {
  final Store store;
  final NearbyOpen open;

  const NearbyTakeScreen({
    super.key,
    required this.store,
    this.open = openNearbyTake,
  });

  @override
  State<NearbyTakeScreen> createState() => _NearbyTakeScreenState();
}

class _NearbyTakeScreenState extends State<NearbyTakeScreen> {
  NearbyTaking? _taking;
  StreamSubscription<AxtNearbyEvent>? _events;
  List<List<bool>>? _modules;
  var _taken = 0;

  /// The questions about apps not known yet, one popup at a time.
  Future<void> _asking = Future.value();

  /// Whether listening began; once, as the page first finds its scopes.
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_open());
  }

  Future<void> _open() async {
    final t = context.t;
    final announcements = AnnouncementsScope.of(context);
    final root = Navigator.of(context, rootNavigator: true);
    final navigator = Navigator.of(context);
    final NearbyTaking taking;
    try {
      taking = await widget.open(widget.store);
    } on Object catch (e) {
      announceFailureWith(
        announcements,
        root,
        t.nearbyNotListening,
        title: t.nearbyNotListeningTitle,
        cause: t.nearbyNotListeningCause,
        fix: t.nearbyNotListeningFix,
        details: '$e',
      );
      if (mounted) navigator.pop();
      return;
    }
    if (!mounted) {
      unawaited(taking.close());
      return;
    }
    setState(() {
      _taking = taking;
      _modules = profileCardQr(taking.code);
    });
    _events = taking.events.listen(_on);
  }

  void _on(AxtNearbyEvent event) {
    final taking = _taking;
    if (!mounted || taking == null) return;
    switch (event) {
      case AxtNearbyKeyUnknown(:final connection):
        _asking = _asking.then((_) => _ask(taking, event, connection));
      case AxtNearbyTaken():
        setState(() => _taken = taking.taken);
      case AxtNearbyOwnDevice():
        AnnouncementsScope.of(context)?.announce(context.t.nearbyOwnDevice);
      case AxtNearbyReady() || AxtNearbyClosed():
        break;
    }
  }

  /// Asks whether the app of [event] may send; Accept remembers it.
  Future<void> _ask(
    NearbyTaking taking,
    AxtNearbyKeyUnknown event,
    int connection,
  ) async {
    if (!mounted) return;
    final t = context.t;
    final app = event.appName?.trim() ?? '';
    final yes = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (context) => AlertDialog(
        key: const ValueKey('nearby-ask'),
        title: Text(
          app.isEmpty ? t.nearbyAskTitleNoName : t.nearbyAskTitle(app),
        ),
        content: Text(t.nearbyAskText(event.shortFingerprint)),
        actions: [
          TextButton(
            key: const ValueKey('nearby-decline'),
            onPressed: () => Navigator.of(context).pop(false),
            child: ActionWords(Icons.close, Text(t.axtDecline)),
          ),
          FilledButton(
            key: const ValueKey('nearby-accept'),
            onPressed: () => Navigator.of(context).pop(true),
            child: ActionWords(Icons.check, Text(t.axtAccept)),
          ),
        ],
      ),
    );
    try {
      if (yes ?? false) {
        await taking.accept(connection);
      } else {
        await taking.decline(connection);
      }
    } on StateError {
      // The app went meanwhile: nothing to answer.
    }
  }

  @override
  void dispose() {
    unawaited(_events?.cancel());
    unawaited(_taking?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final taking = _taking;
    final modules = _modules;
    return Scaffold(
      appBar: pageBar(context, title: t.nearbyTake),
      body: SingleChildScrollView(
        padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (taking == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              Text(t.nearbyTakeHint),
              const SizedBox(height: 16),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: modules == null
                      ? SelectableText(taking.code)
                      : AspectRatio(
                          aspectRatio: 1,
                          child: CustomPaint(
                            key: const ValueKey('nearby-qr'),
                            painter: QrPainter(modules),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                t.nearbyTakenCount(_taken),
                key: const ValueKey('nearby-count'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                key: const ValueKey('nearby-close'),
                onPressed: () => Navigator.of(context).pop(),
                child: ActionWords(Icons.close, Text(t.close)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What the send page needs of [AxtNearbySend].
abstract interface class NearbySending {
  Future<AxtNearbySent> get done;
  int get sent;
  Future<void> close();
}

/// Connects to the app nearby of [code] and sends it the Notes [ids];
/// throws [AxtNearbyRefused] as [AxtNearbySend.start] does.
typedef NearbyStart = Future<NearbySending> Function(
  Store store,
  String code,
  List<String> ids, {
  required bool secrets,
});

/// Sends with the core.
Future<NearbySending> startNearbySend(
  Store store,
  String code,
  List<String> ids, {
  required bool secrets,
}) async =>
    _LiveSend(await AxtNearbySend.start(store, code, ids, secrets: secrets));

final class _LiveSend implements NearbySending {
  final AxtNearbySend _send;

  _LiveSend(this._send);

  @override
  Future<AxtNearbySent> get done => _send.done;

  @override
  int get sent => _send.sent;

  @override
  Future<void> close() => _send.close();
}

/// "Send to an app nearby…" on the Notes [noteIds] (obf-1033): a Note in
/// the trash or merged is left out, as for an AXT file; Logins among
/// them ask once whether their secrets go along (obf-1200); then the
/// page that scans the other app's code.
Future<void> sendToNearby(
  BuildContext context,
  Store store,
  List<String> noteIds,
) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context);
  final notes = Notes(store);
  final going = [
    for (final id in noteIds)
      if (notes.byId(id) case final note?
          when !note.isTrashed && !note.isMerged)
        id,
  ];
  if (going.isEmpty) {
    announcements?.announce(t.axtNoNotes);
    return;
  }
  final secrets = await askLoginSecrets(
    context,
    Logins(store).holdsLogins(going),
  );
  if (secrets == null) return;
  await navigator.push(
    MaterialPageRoute<void>(
      builder: (_) =>
          NearbySendScreen(store: store, noteIds: going, secrets: secrets),
    ),
  );
}

/// The page that sends the Notes [noteIds] to an app nearby: one line
/// on what to do, the camera's scan and a picture's QR code, then what
/// went. Sent, the top says how many and the page closes; anything else
/// is said at the top with why, and the page stays for another scan.
class NearbySendScreen extends StatefulWidget {
  final Store store;
  final List<String> noteIds;
  final bool secrets;
  final NearbyStart start;

  const NearbySendScreen({
    super.key,
    required this.store,
    required this.noteIds,
    required this.secrets,
    this.start = startNearbySend,
  });

  @override
  State<NearbySendScreen> createState() => _NearbySendScreenState();
}

class _NearbySendScreenState extends State<NearbySendScreen> {
  NearbySending? _sending;
  Timer? _progress;
  var _busy = false;
  var _sent = 0;

  @override
  void dispose() {
    _progress?.cancel();
    unawaited(_sending?.close());
    super.dispose();
  }

  /// Reads the code in a photo taken with the camera, or with [camera]
  /// off in a picture the user picks, and sends.
  Future<void> _scan({required bool camera}) async {
    final photos = PhotoScope.of(context);
    final pairing = PairingScope.of(context);
    final Uint8List? picture = camera
        ? await photos.takePhoto()
        : (await photos.pickPhotos()).firstOrNull;
    if (!mounted || picture == null) return;
    setState(() => _busy = true);
    final code = await pairing.readQr(picture);
    if (!mounted) return;
    if (code == null) {
      setState(() => _busy = false);
      _failed(context.t.nearbyNoCode, context.t.nearbyNoCodeFix, 'no QR');
      return;
    }
    await _send(code);
  }

  Future<void> _send(String code) async {
    final t = context.t;
    final announcements = AnnouncementsScope.of(context);
    final navigator = Navigator.of(context);
    final NearbySending sending;
    try {
      sending = await widget.start(
        widget.store,
        code,
        widget.noteIds,
        secrets: widget.secrets,
      );
    } on AxtNearbyRefused catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      switch (e.reason) {
        case AxtNearbyRefusal.noCode:
          _failed(t.nearbyNoCode, t.nearbyNoCodeFix, '$e');
        case AxtNearbyRefusal.ownDevice:
          _failed(t.nearbyOwnCode, t.nearbyOwnCodeFix, '$e');
      }
      return;
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _failed(t.nearbyBrokeOff, t.nothingLostFix, '$e');
      return;
    }
    if (!mounted) {
      unawaited(sending.close());
      return;
    }
    _sending = sending;
    _progress = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted && sending.sent != _sent) {
        setState(() => _sent = sending.sent);
      }
    });
    final AxtNearbySent end;
    try {
      end = await sending.done;
    } finally {
      _progress?.cancel();
      _progress = null;
      _sending = null;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _sent = 0;
    });
    switch (end.end) {
      case AxtNearbyEnd.sent:
        announcements?.announce(t.nearbySent(end.sent, end.acknowledged));
        navigator.pop();
      case AxtNearbyEnd.declined:
        _failed(t.nearbyDeclined, t.nearbyDeclinedFix, 'declined');
      case AxtNearbyEnd.notConnected:
        _failed(t.nearbyNotConnected, t.nearbyNotConnectedFix, 'no answer');
      case AxtNearbyEnd.ownDevice:
        _failed(t.nearbyOwnCode, t.nearbyOwnCodeFix, 'own key');
      case AxtNearbyEnd.failed:
        _failed(t.nearbyBrokeOff, t.nothingLostFix, end.message ?? 'failed');
    }
  }

  /// Says at the top that nothing went, [cause] and [fix] behind the tap.
  void _failed(String cause, String fix, String details) {
    final t = context.t;
    announceFailure(
      context,
      t.nearbyNotSent,
      title: t.nearbyNotSentTitle,
      cause: cause,
      fix: fix,
      details: 'nearby: $details',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final photos = PhotoScope.of(context);
    return Scaffold(
      appBar: pageBar(context, title: t.nearbySendTitle),
      body: SingleChildScrollView(
        padding: clearOfSystemBars(context, const EdgeInsets.all(24)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.nearbySendHint),
            const SizedBox(height: 16),
            if (photos.available) ...[
              FilledButton.icon(
                key: const ValueKey('nearby-scan'),
                onPressed: _busy ? null : () => unawaited(_scan(camera: true)),
                icon: besideWords(context, const Icon(Icons.qr_code_scanner)),
                label: ActionWords(Icons.qr_code_scanner, Text(t.nearbyScan)),
              ),
              const SizedBox(height: 8),
            ],
            if (photos.pickable) ...[
              OutlinedButton.icon(
                key: const ValueKey('nearby-picture'),
                onPressed: _busy ? null : () => unawaited(_scan(camera: false)),
                icon: besideWords(context, const Icon(Icons.image_outlined)),
                label: ActionWords(
                  Icons.image_outlined,
                  Text(t.loginCodePicture),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (_busy) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      t.nearbySending(_sent),
                      key: const ValueKey('nearby-sending'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
