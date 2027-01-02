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
import 'pictograms.dart';
import 'profile.dart';
import 'system_bars.dart';

/// Profile cards on the phone (ADR 0017, #107, #144): the own card sent
/// as a small file through the app the user picks or shown as a QR, and
/// another person's card opened from a file, a scan, a picture or a
/// pasted link. Since obf-1332 (ADR 0088) the file is an AXT file of one
/// Profile record, and the QR a small code with which two phones on the
/// same network exchange their Profiles in one step, shown above the
/// camera on one page since obf-1331; card files, links and the QR's card
/// of earlier versions still open.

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

/// Opens Exchange in person (obf-1331), the own Profile's code above the
/// camera, from the Profile and from People, or announces that there is
/// no card yet.
Future<void> showProfileExchange(BuildContext context, Store store) async {
  if (store.profileCard() == null) {
    _announceNoCard(context);
    return;
  }
  final ways = ProfileExchangeScope.of(context);
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ExchangeProfilesScreen(
        store: store,
        open: ways?.open ?? listenForProfiles,
        scan: ways?.scan ?? scanProfileCode,
      ),
    ),
  );
}

/// How Exchange in person listens and scans, where a test or a guide
/// frame stands in for the network; without it, the core's.
class ProfileExchangeScope extends InheritedWidget {
  final ProfileShow open;
  final ProfileScan scan;

  const ProfileExchangeScope({
    super.key,
    required this.open,
    required this.scan,
    required super.child,
  });

  /// The ways set, or null for the core's; read once, so it does not
  /// listen.
  static ProfileExchangeScope? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ProfileExchangeScope>();

  @override
  bool updateShouldNotify(ProfileExchangeScope oldWidget) =>
      open != oldWidget.open || scan != oldWidget.scan;
}

/// What Exchange in person needs of [ProfileExchange], so a test or a guide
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

/// The own Profile's code and the camera on one page to exchange
/// Profiles in person (obf-1331, ADR 0088): the small QR on top, dark on
/// white, and **Scan their QR** under it. Whoever scans first starts
/// it, and both Profiles go both ways at once, pictures included: the
/// one who scans takes the other verified, the one scanned takes them
/// not verified. The page says that both phones need the same network.
/// The other person's Profile takes this page's place; a failure is said
/// at the top and the page stays for another try. A scanned card QR of
/// an earlier version adds them as before, verified. Leaving the page
/// ends listening.
class ExchangeProfilesScreen extends StatefulWidget {
  final Store store;
  final ProfileShow open;
  final ProfileScan scan;

  const ExchangeProfilesScreen({
    super.key,
    required this.store,
    this.open = listenForProfiles,
    this.scan = scanProfileCode,
  });

  @override
  State<ExchangeProfilesScreen> createState() => _ExchangeProfilesScreenState();
}

class _ExchangeProfilesScreenState extends State<ExchangeProfilesScreen> {
  ProfileShowing? _showing;
  StreamSubscription<ProfileExchanged>? _outcomes;
  List<List<bool>>? _modules;

  /// Whether listening began; once, as the page first finds its scopes.
  var _started = false;

  /// Counts the starts and ends of listening, so a listener that comes
  /// after the page stopped listening is closed at once.
  var _round = 0;

  /// Whether the page waits for its code; false once it shows or could
  /// not listen, when the camera still works.
  var _opening = true;

  /// Whether the camera or an exchange this phone started runs.
  var _busy = false;

  /// Whether an exchange this phone started runs, which can take a while.
  var _exchanging = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_listen());
  }

  /// Listens for a phone that scans the own code. Without a card the page
  /// closes, as no exchange can start; when the network refuses, the
  /// page says so at the top and stays for the camera.
  Future<void> _listen() async {
    final t = context.t;
    final announcements = AnnouncementsScope.of(context);
    final root = Navigator.of(context, rootNavigator: true);
    final navigator = Navigator.of(context);
    final round = ++_round;
    final ProfileShowing? showing;
    try {
      showing = await widget.open(widget.store);
    } on Object catch (e) {
      if (round != _round) return;
      announceFailureWith(
        announcements,
        root,
        t.profileExchangeNotListening,
        title: t.nearbyNotListeningTitle,
        cause: t.nearbyNotListeningCause,
        fix: t.nearbyNotListeningFix,
        details: 'profile exchange: $e',
      );
      if (mounted) setState(() => _opening = false);
      return;
    }
    if (!mounted || round != _round) {
      unawaited(showing?.close());
      return;
    }
    if (showing == null) {
      _announceNoCardWith(t, announcements, root);
      navigator.pop();
      return;
    }
    final shown = showing;
    setState(() {
      _opening = false;
      _showing = shown;
      _modules = profileCardQr(shown.code);
    });
    _outcomes = shown.exchanged.listen(_exchanged);
  }

  /// The other person scanned first.
  void _exchanged(ProfileExchanged outcome) {
    if (!mounted) return;
    unawaited(showProfileExchanged(context, outcome, replace: true));
  }

  /// Ends listening, before this phone starts an exchange of its own.
  void _stopListening() {
    _round++;
    _opening = false;
    unawaited(_outcomes?.cancel());
    final showing = _showing;
    _outcomes = null;
    _showing = null;
    _modules = null;
    unawaited(showing?.close());
  }

  /// Takes a photo of their QR with the camera: in person.
  Future<void> _scan() async {
    setState(() => _busy = true);
    final photo = await PhotoScope.of(context).takePhoto();
    if (!mounted) return;
    // Their scan of the own code may have opened them meanwhile.
    if (photo == null || !(ModalRoute.isCurrentOf(context) ?? false)) {
      setState(() => _busy = false);
      return;
    }
    final text = await PairingScope.of(context).readQr(photo);
    if (!mounted) return;
    if (text == null) {
      setState(() => _busy = false);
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
    final opened = widget.store.openProfileCard(text, inPerson: true);
    if (opened.taken != CardTaken.unreadable) {
      setState(() => _busy = false);
      await showCardOpened(context, opened, replace: true);
      return;
    }
    await _exchange(text);
  }

  /// Exchanges the Profiles with the phone whose code [text] is, when it
  /// is one; says so when it is neither a card nor such a code. Listening
  /// ends first and starts anew when the page stays.
  Future<void> _exchange(String text) async {
    _stopListening();
    setState(() => _exchanging = true);
    ProfileExchanged? outcome;
    Object? error;
    try {
      outcome = await widget.scan(widget.store, text);
    } on Object catch (e) {
      error = e;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _exchanging = false;
    });
    if (outcome == null) {
      final t = context.t;
      announceFailure(
        context,
        t.profileExchangeFailed,
        title: t.profileExchangeFailedTitle,
        cause: t.profileExchangeNotConnected,
        fix: t.profileExchangeNetworkFix,
        details: 'profile exchange: $error',
      );
    } else {
      // Returns once the page stays, or when their Profile, which took
      // its place, closes.
      await showProfileExchanged(context, outcome, replace: true);
    }
    if (!mounted) return;
    setState(() => _opening = true);
    unawaited(_listen());
  }

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final showing = _showing;
    final modules = _modules;
    final photos = PhotoScope.of(context);
    return Scaffold(
      appBar: pageBar(context, title: t.profileExchangeInPerson),
      body: SingleChildScrollView(
        padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showing != null)
              Center(
                child: ConstrainedBox(
                  // Small enough that the camera stays in sight under it.
                  constraints: const BoxConstraints(maxWidth: 280),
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
              )
            else if (_opening)
              const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 16),
            Text(t.profileExchangeHint),
            const SizedBox(height: 8),
            Text(
              t.profileExchangeNetwork,
              key: const ValueKey('profile-qr-network'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            if (photos.available)
              FilledButton.icon(
                key: const ValueKey('exchange-scan'),
                onPressed: _busy ? null : _scan,
                icon: besideWords(context, const Icon(Icons.qr_code_scanner)),
                label: ActionWords(
                  Icons.qr_code_scanner,
                  Text(t.personAddScan),
                ),
              ),
            if (_exchanging) ...[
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
                      t.profileExchanging,
                      key: const ValueKey('exchange-exchanging'),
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

/// Adds a person from their Profile card: a QR in a picture, such as a
/// screenshot, or their link pasted; both take them not verified. The
/// camera is on Exchange in person since obf-1331, and a picture of the
/// code for an exchange exchanges nothing, as it would verify without
/// the person there. Once they are in People, their Profile takes this
/// page's place.
class AddPersonScreen extends StatefulWidget {
  final Store store;

  const AddPersonScreen({super.key, required this.store});

  @override
  State<AddPersonScreen> createState() => _AddPersonScreenState();
}

class _AddPersonScreenState extends State<AddPersonScreen> {
  final _link = TextEditingController();
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  /// Reads their QR in a picture the user picks, such as a screenshot.
  Future<void> _picture() async {
    final pictures = await PhotoScope.of(context).pickPhotos();
    if (!mounted || pictures.isEmpty) return;
    setState(() => _busy = true);
    final text = await PairingScope.of(context).readQr(pictures.first);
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
    final opened = widget.store.openProfileCard(text);
    if (opened.taken != CardTaken.unreadable) {
      await _opened(opened);
      return;
    }
    // An exchange takes the other person verified, which a picture from
    // anywhere must not do: their phone's code goes by camera.
    await showProfileExchanged(
      context,
      const ProfileExchanged(ProfileExchangeEnd.noCode),
      replace: true,
    );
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
            if (photos.pickable) ...[
              // Add stays the one filled button of the page (obf-1100).
              OutlinedButton.icon(
                key: const ValueKey('add-person-picture'),
                onPressed: _busy ? null : _picture,
                icon: besideWords(context, const Icon(Icons.image_outlined)),
                label: ActionWords(
                  Icons.image_outlined,
                  Text(t.personAddPicture),
                ),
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
              child: ActionWords(Icons.person_outline, Text(t.personAddOpen)),
            ),
          ],
        ),
      ),
    );
  }
}
