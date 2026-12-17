import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:qr/qr.dart';

import '../l10n/app_localizations.dart';

import 'announcements.dart';
import 'axt_export.dart' show axtMimeType;
import 'bundle_platform.dart';
import 'failure_dialog.dart';
import 'host_screen.dart';
import 'l10n.dart';
import 'page_bar.dart';
import 'pairing_platform.dart';
import 'person_screen.dart';
import 'photo_platform.dart';
import 'profile.dart';
import 'system_bars.dart';

/// Profile cards on the phone (ADR 0017, #107, #144): the own card sent
/// as a small file through the app the user picks or shown as a QR, and
/// another person's card opened from a file, a scan, a picture or a
/// pasted link. Since obf-1332 (ADR 0088) the file is an AXT file of one
/// Profile record, and the QR a small code with which two phones on the
/// same network exchange their Profiles in one step; card files, links
/// and the QR's card of earlier versions still open.

/// Shares the own Profile as an AXT file of one Profile record (obf-1332,
/// ADR 0088), named after the own Profile, `Ann.axt`, through the app
/// the user picks; [back] when it answers a card the user opened.
/// Announces a failure when there is no card yet, no file could be
/// written or no app takes it, why behind the tap; returns whether an
/// app took it.
Future<bool> sendProfileCard(
  BuildContext context,
  Store store, {
  bool back = false,
}) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final files = BundleScope.of(context);
  void notSent(String cause, String fix, String details) => announceFailureWith(
    announcements,
    navigator,
    t.profileCardNotSent,
    title: t.profileCardNotSentTitle,
    cause: cause,
    fix: fix,
    details: details,
  );
  final Uint8List? bytes;
  try {
    bytes = await AxtFiles(store).writeProfile(back: back);
  } on Exception catch (e) {
    notSent(t.profileCardNotWrittenCause, t.nothingLostFix, '$e');
    return false;
  } on Error catch (e) {
    // What the AXT library refuses as an Error is told as any failure.
    notSent(t.profileCardNotWrittenCause, t.nothingLostFix, '$e');
    return false;
  }
  if (bytes == null) {
    _announceNoCardWith(t, announcements, navigator);
    return false;
  }
  final name = profileDisplayName(t, store.ownProfile?.name ?? '');
  final path = await files.exportPath(profileAxtFileName(name));
  if (path == null) {
    notSent(
      t.profileCardNotWrittenCause,
      t.nothingLostFix,
      'profile card: no path to write the file to',
    );
    return false;
  }
  try {
    File(path).writeAsBytesSync(bytes);
  } on FileSystemException catch (e) {
    notSent(t.profileCardNotWrittenCause, t.nothingLostFix, '$e');
    return false;
  }
  final shared = await files.share(path, type: axtMimeType);
  if (shared == ShareOutcome.noApp) {
    notSent(
      t.profileCardNoApp,
      t.profileCardNoAppFix,
      'profile card: no app took the file',
    );
  }
  return shared == ShareOutcome.taken;
}

/// Announces that no Profile card could be made yet, why behind the tap.
void _announceNoCard(BuildContext context) => _announceNoCardWith(
  context.t,
  AnnouncementsScope.of(context),
  Navigator.of(context, rootNavigator: true),
);

/// [_announceNoCard] with what it needs taken before an `await`.
void _announceNoCardWith(
  AppLocalizations t,
  Announcements? announcements,
  NavigatorState navigator,
) => announceFailureWith(
  announcements,
  navigator,
  t.profileCardNotMade,
  title: t.profileCardNotMadeTitle,
  cause: t.profileCardNotYetCause,
  fix: t.profileCardNotYet,
  details: 'profile card: this Device is not bound to the Profile yet',
);

/// Shows the own Profile's code for an exchange of Profiles nearby
/// (obf-1332), or announces that there is no card yet.
Future<void> showProfileQr(BuildContext context, Store store) async {
  if (store.profileCard() == null) {
    _announceNoCard(context);
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ProfileQrScreen(store: store)),
  );
}

/// What the QR page needs of [ProfileExchange], so a test or a guide
/// frame can stand in for the network.
abstract interface class ProfileShowing {
  /// The text of the small QR code to show.
  String get code;

  /// How each connection of a phone that scanned [code] ended.
  Stream<ProfileExchanged> get exchanged;

  /// Ends listening and every connection.
  Future<void> close();
}

/// Starts listening for a phone that scans the own Profile's code; null
/// when this Device makes no card.
typedef ProfileShow = Future<ProfileShowing?> Function(Store store);

/// Listens with the core on [address], or on every IPv4 address of the
/// phone.
Future<ProfileShowing?> listenForProfiles(
  Store store, {
  InternetAddress? address,
}) async {
  final exchange = await ProfileExchange.listen(store, address: address);
  return exchange == null ? null : _LiveShowing(exchange);
}

final class _LiveShowing implements ProfileShowing {
  final ProfileExchange _exchange;

  _LiveShowing(this._exchange);

  @override
  String get code => _exchange.code;

  @override
  Stream<ProfileExchanged> get exchanged => _exchange.exchanged;

  @override
  Future<void> close() => _exchange.close();
}

/// Connects to the phone showing [code] and exchanges the two Profiles.
typedef ProfileScan = Future<ProfileExchanged> Function(
  Store store,
  String code,
);

/// Exchanges with the core.
Future<ProfileExchanged> scanProfileCode(Store store, String code) =>
    ProfileExchange.scan(store, code);

/// Shows how an exchange of Profiles nearby ended (obf-1332): the other
/// person's Profile as an opened card shows it ([showCardOpened]), with
/// [replace] in the place of the page it ran on, and at the top whether
/// the own Profile went to them too; else why nothing came, behind the
/// tap.
Future<void> showProfileExchanged(
  BuildContext context,
  ProfileExchanged outcome, {
  required bool replace,
}) async {
  final t = context.t;
  final taken = outcome.taken;
  if (outcome.end == ProfileExchangeEnd.noCard) {
    _announceNoCard(context);
    return;
  }
  if (outcome.end == ProfileExchangeEnd.exchanged && taken != null) {
    // When nobody was added, [showCardOpened] says why instead.
    if (const {
      CardTaken.added,
      CardTaken.updated,
      CardTaken.unchanged,
    }.contains(taken.taken)) {
      AnnouncementsScope.of(context)?.announce(
        outcome.sent ? t.profileExchangeSent : t.profileExchangeNotSent,
      );
    }
    await showCardOpened(context, taken, replace: replace);
    return;
  }
  final (cause, fix) = switch (outcome.end) {
    ProfileExchangeEnd.ownDevice => (
      t.profileExchangeOwn,
      t.profileExchangeOwnFix,
    ),
    ProfileExchangeEnd.noCode => (
      t.profileExchangeNoCode,
      t.profileExchangeNoCodeFix,
    ),
    ProfileExchangeEnd.exchanged => (
      t.profileExchangeNothingCame,
      t.profileExchangeNetworkFix,
    ),
    _ => (t.profileExchangeNotConnected, t.profileExchangeNetworkFix),
  };
  announceFailure(
    context,
    t.profileExchangeFailed,
    title: t.profileExchangeFailedTitle,
    cause: cause,
    fix: fix,
    details:
        'profile exchange: ${outcome.end.name}, '
        '${taken == null ? 'no card came' : taken.taken.name}, '
        'sent: ${outcome.sent}',
  );
}

/// The modules of the QR of the card [link], dark as true; error
/// correction L, so a card of several Devices still fits and its modules
/// stay large enough to read from a photo. Null when it fits no QR.
List<List<bool>>? profileCardQr(String link) {
  try {
    final image = QrImage(
      QrCode(
        payload: QrPayload.fromString(link),
        errorCorrectLevel: QrErrorCorrectLevel.low,
      ),
    );
    return [
      for (var r = 0; r < image.moduleCount; r++)
        [for (var c = 0; c < image.moduleCount; c++) image.isDark(r, c)],
    ];
  } on InputTooLongException {
    return null;
  }
}

/// Shows what opening a card did: the person's Profile when they are in
/// People now, with "Send yours back" when they were new here, else that
/// nobody was added, why behind the tap; with [replace] the person's
/// Profile takes the place of the page it was opened on.
Future<void> showCardOpened(
  BuildContext context,
  CardOpened opened, {
  required bool replace,
}) async {
  final t = context.t;
  final why = switch (opened.taken) {
    CardTaken.added || CardTaken.updated || CardTaken.unchanged => null,
    CardTaken.own => (t.cardOwn, t.cardOwnFix),
    CardTaken.blocked => (t.cardBlocked, t.blockedFix),
    CardTaken.refused => (t.cardRefused, t.cardRefusedFix),
    CardTaken.unreadable => (t.cardUnreadableCause, t.cardAskAgainFix),
    CardTaken.needsUpdate => (t.sentItemNeedsUpdate, t.updateOpenAgainFix),
  };
  final id = opened.id;
  if (why != null || id == null) {
    final (cause, fix) = why ?? (t.cardUnreadableCause, t.cardAskAgainFix);
    announceFailure(
      context,
      t.cardNotAdded,
      title: t.cardNotAddedTitle,
      cause: cause,
      fix: fix,
      details: 'profile card: ${opened.taken.name}',
    );
    return;
  }
  final route = personRoute(context, id, offerBack: opened.offerBack);
  if (route == null) return;
  final navigator = Navigator.of(context);
  await (replace ? navigator.pushReplacement(route) : navigator.push(route));
}

/// The own Profile's code for an exchange of Profiles nearby (obf-1332,
/// ADR 0088), a small QR dark on white, while the page is open: the
/// other person scans it under Add a person, and both Profiles go both
/// ways at once, pictures included; scanned, it marks the user verified
/// for them. The page says that both phones need the same network. The
/// person who scanned it is added, not verified, and their Profile takes
/// this page's place; a failure is said at the top and the page stays.
/// Leaving the page ends listening.
class ProfileQrScreen extends StatefulWidget {
  final Store store;
  final ProfileShow open;

  const ProfileQrScreen({
    super.key,
    required this.store,
    this.open = listenForProfiles,
  });

  @override
  State<ProfileQrScreen> createState() => _ProfileQrScreenState();
}

class _ProfileQrScreenState extends State<ProfileQrScreen> {
  ProfileShowing? _showing;
  StreamSubscription<ProfileExchanged>? _outcomes;
  List<List<bool>>? _modules;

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
    final ProfileShowing? showing;
    try {
      showing = await widget.open(widget.store);
    } on Object catch (e) {
      announceFailureWith(
        announcements,
        root,
        t.profileExchangeNotListening,
        title: t.nearbyNotListeningTitle,
        cause: t.nearbyNotListeningCause,
        fix: t.nearbyNotListeningFix,
        details: 'profile exchange: $e',
      );
      if (mounted) navigator.pop();
      return;
    }
    if (showing == null) {
      _announceNoCardWith(t, announcements, root);
      if (mounted) navigator.pop();
      return;
    }
    if (!mounted) {
      unawaited(showing.close());
      return;
    }
    final shown = showing;
    setState(() {
      _showing = shown;
      _modules = profileCardQr(shown.code);
    });
    _outcomes = shown.exchanged.listen(_exchanged);
  }

  void _exchanged(ProfileExchanged outcome) {
    if (!mounted) return;
    unawaited(showProfileExchanged(context, outcome, replace: true));
  }

  @override
  void dispose() {
    unawaited(_outcomes?.cancel());
    unawaited(_showing?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final showing = _showing;
    final modules = _modules;
    return Scaffold(
      appBar: pageBar(context, title: t.profileQrTitle),
      body: SingleChildScrollView(
        padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showing == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: modules == null
                      ? SelectableText(
                          showing.code,
                          key: const ValueKey('profile-qr-text'),
                        )
                      : AspectRatio(
                          aspectRatio: 1,
                          child: CustomPaint(
                            key: const ValueKey('profile-qr'),
                            painter: QrPainter(modules),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              Text(t.profileExchangeHint),
              const SizedBox(height: 8),
              Text(
                t.profileExchangeNetwork,
                key: const ValueKey('profile-qr-network'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Adds a person from their Profile card: their QR scanned with the
/// camera, which marks them verified at once, a QR in a picture, or
/// their link pasted. The code of a phone showing its Profile for an
/// exchange (obf-1332) exchanges the two Profiles at once, theirs
/// verified. Once they are in People, their Profile takes this page's
/// place.
class AddPersonScreen extends StatefulWidget {
  final Store store;
  final ProfileScan scan;

  const AddPersonScreen({
    super.key,
    required this.store,
    this.scan = scanProfileCode,
  });

  @override
  State<AddPersonScreen> createState() => _AddPersonScreenState();
}

class _AddPersonScreenState extends State<AddPersonScreen> {
  final _link = TextEditingController();
  String? _error;
  var _busy = false;

  /// Whether an exchange of Profiles runs, which can take a while.
  var _exchanging = false;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  /// Takes a photo of their QR with the camera: in person.
  Future<void> _scan() async {
    final photo = await PhotoScope.of(context).takePhoto();
    if (!mounted || photo == null) return;
    await _read(photo, inPerson: true);
  }

  /// Reads their QR in a picture the user picks, such as a screenshot.
  Future<void> _picture() async {
    final pictures = await PhotoScope.of(context).pickPhotos();
    if (!mounted || pictures.isEmpty) return;
    await _read(pictures.first, inPerson: false);
  }

  Future<void> _read(Uint8List picture, {required bool inPerson}) async {
    setState(() => _busy = true);
    final text = await PairingScope.of(context).readQr(picture);
    if (!mounted) return;
    setState(() => _busy = false);
    if (text == null) {
      final t = context.t;
      announceFailure(
        context,
        t.cardNotRead,
        title: t.cardNotReadTitle,
        cause: t.cardNoQr,
        fix: t.cardNoQrFix,
        details: 'profile card: no QR code in the picture',
      );
      return;
    }
    final opened = widget.store.openProfileCard(text, inPerson: inPerson);
    if (opened.taken != CardTaken.unreadable) {
      await _opened(opened);
      return;
    }
    if (!inPerson) {
      // An exchange takes the other person verified, which a picture
      // from anywhere must not do: their phone's code goes by camera.
      await showProfileExchanged(
        context,
        const ProfileExchanged(ProfileExchangeEnd.noCode),
        replace: true,
      );
      return;
    }
    await _exchange(text);
  }

  /// Exchanges the Profiles with the phone whose code [text] is, when it
  /// is one; says so when it is neither a card nor such a code.
  Future<void> _exchange(String text) async {
    setState(() {
      _busy = true;
      _exchanging = true;
    });
    final ProfileExchanged outcome;
    try {
      outcome = await widget.scan(widget.store, text);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _exchanging = false;
      });
      final t = context.t;
      announceFailure(
        context,
        t.profileExchangeFailed,
        title: t.profileExchangeFailedTitle,
        cause: t.profileExchangeNotConnected,
        fix: t.profileExchangeNetworkFix,
        details: 'profile exchange: $e',
      );
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _exchanging = false;
    });
    await showProfileExchanged(context, outcome, replace: true);
  }

  /// Opens the pasted link; one that is no card is the field's error.
  Future<void> _open() async {
    final opened = widget.store.openProfileCard(_link.text);
    if (opened.taken == CardTaken.unreadable) {
      setState(() => _error = context.t.cardUnreadable);
      return;
    }
    setState(() => _error = null);
    await _opened(opened);
  }

  Future<void> _opened(CardOpened opened) =>
      showCardOpened(context, opened, replace: true);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final photos = PhotoScope.of(context);
    return Scaffold(
      appBar: pageBar(context, title: t.personAdd),
      body: SingleChildScrollView(
        padding: clearOfSystemBars(context, const EdgeInsets.all(24)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.personAddIntro),
            const SizedBox(height: 16),
            if (photos.available) ...[
              // Add stays the one filled button of the page (obf-1100).
              OutlinedButton.icon(
                key: const ValueKey('add-person-scan'),
                onPressed: _busy ? null : _scan,
                icon: const Icon(Icons.qr_code_scanner),
                label: Text(t.personAddScan),
              ),
              const SizedBox(height: 8),
            ],
            if (photos.pickable) ...[
              OutlinedButton.icon(
                key: const ValueKey('add-person-picture'),
                onPressed: _busy ? null : _picture,
                icon: const Icon(Icons.image_outlined),
                label: Text(t.personAddPicture),
              ),
              const SizedBox(height: 16),
            ],
            if (_exchanging) ...[
              Row(
                children: [
                  const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      t.profileExchanging,
                      key: const ValueKey('add-person-exchanging'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              key: const ValueKey('add-person-link'),
              controller: _link,
              keyboardType: TextInputType.url,
              autocorrect: false,
              enableSuggestions: false,
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(
                labelText: t.personAddLink,
                errorText: _error,
                errorMaxLines: 3,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: const ValueKey('add-person-open'),
              onPressed: _busy ? null : _open,
              child: Text(t.personAddOpen),
            ),
          ],
        ),
      ),
    );
  }
}
