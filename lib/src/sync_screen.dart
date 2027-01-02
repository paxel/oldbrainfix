import 'dates.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_lock.dart';
import 'auto_sync.dart';
import 'bundle_platform.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'sent_item_screen.dart';
import 'spotlight.dart';
import 'conflicts_screen.dart';
import 'failure_dialog.dart';
import 'folder_platform.dart';
import 'host_screen.dart';
import 'l10n.dart';
import 'look.dart';
import 'pairing_platform.dart';
import 'photo_platform.dart';
import 'place_names.dart';
import 'profile.dart';
import 'system_bars.dart';
import 'tap_mark.dart';

/// How a sync is run; the app passes the core's [lanSync], tests a fake.
typedef Join = Future<SyncResult> Function(
  Store store,
  PairInfo info, {
  required String name,
});

/// Sync, behind the Profile picture (UI laws): joins the Device the pair code
/// names, scanned from a photo of its screen or typed in, or shows this
/// Device's code for the other to join ([HostScreen]), leads to the
/// Conflicts, and lists the paired Devices with when they last synced,
/// each of which can be forgotten, and those that host kept from syncing
/// on their own. The shared folder is picked and forgotten here too,
/// with how its last sync went, and a bundle file is sent, for a paired
/// Device or of everything, and one imported. What a sync did, or why it
/// did not, is announced at the top; Conflicts it found are announced
/// with a way to them.
///
/// On the first start, adding a Device of one's own ([firstStart]), it
/// shows only the ways to pair and pops with true once a sync went
/// through, either way round, and with false once one failed or the
/// user turned the Device asking away.
class SyncScreen extends StatefulWidget {
  final Store store;

  /// How a pair code is joined and this Device's code hosted; without
  /// them, the app's ([SyncWaysScope]), else on the store here.
  final Join? join;
  final StartHosting? host;
  final bool firstStart;

  /// The waits between the tries of a join that broke off
  /// ([joinRetryWaits]); tests hand in none to wait.
  final List<Duration> retryWaits;

  const SyncScreen({
    super.key,
    required this.store,
    this.join,
    this.host,
    this.firstStart = false,
    this.retryWaits = joinRetryWaits,
  });

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final _code = TextEditingController();

  /// Whether the code typed is no pair code, or one of a later version;
  /// said under the field until it changes.
  var _codeInvalid = false;
  var _busy = false;

  /// What the busy row says while a code is joined: confirm on the
  /// other Device, which may ask its user first (obf-1171).
  String? _waitingOn;
  late var _paired = widget.store.pairedDevices();

  /// Whether Ask is switched on (#333), which alone shows the addresses
  /// by hand; one kept is tried by sync either way.
  late final _askOn = widget.store.askOn;
  var _conflicts = 0;

  /// The shared folder's name for people, once known.
  String? _folderName;
  var _folderBusy = false;
  var _named = false;

  /// The paired Device the next bundle is for; everything when null.
  String? _bundleFor;
  var _bundleBusy = false;

  /// The app's automatic sync, whose changes to the paired Devices' rows
  /// (obf-1298) this page follows; none in some tests.
  AutoSync? _auto;

  /// Moves "synced 5 min ago" on while the page stays open.
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) => _reread());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _countConflicts();
    if (!_named) {
      _named = true;
      unawaited(_nameFolder());
    }
    final auto = AutoSyncScope.of(context);
    if (!identical(auto, _auto)) {
      _auto?.paired.removeListener(_reread);
      _auto = auto?..paired.addListener(_reread);
    }
  }

  /// Reads the paired Devices again, as a sync or discovery changed them.
  void _reread() {
    if (!mounted) return;
    setState(() => _paired = widget.store.pairedDevices());
  }

  Future<void> _nameFolder() async {
    final folder = widget.store.syncFolder;
    if (folder == null) return;
    final name = await FolderScope.of(context).displayName(folder);
    if (!mounted) return;
    setState(() => _folderName = name);
  }

  /// Picks the shared folder and syncs through it at once.
  Future<void> _pickFolder() async {
    final folders = FolderScope.of(context);
    final picked = await folders.pick();
    if (!mounted || picked == null) return;
    widget.store.chooseSyncFolder(picked);
    final name = await folders.displayName(picked);
    if (!mounted) return;
    final auto = AutoSyncScope.of(context);
    setState(() {
      _folderName = name;
      _folderBusy = true;
    });
    auto?.devicesChanged();
    try {
      await (auto?.syncFolder() ??
          folderRound(widget.store, folders.open(picked)));
    } on Object {
      // Kept as the status; the next round tries again.
    }
    if (!mounted) return;
    setState(() {
      _folderBusy = false;
      _countConflicts();
    });
  }

  void _forgetFolder() {
    widget.store.forgetSyncFolder();
    setState(() => _folderName = null);
    AutoSyncScope.of(context)?.devicesChanged();
  }

  /// How the shared folder's last sync went, in words.
  String _folderStatus(AppLocalizations t, DateFormat when) {
    final status = widget.store.folderStatus;
    if (_folderBusy) return t.syncSyncing;
    if (status == null) return t.folderNotYet;
    final at = when.format(status.at.toLocal());
    if (status.failed) return t.folderUnreachable(at);
    final synced = t.folderSynced(at, status.entriesIn);
    return status.unreadable == 0
        ? synced
        : '$synced\n${t.folderUnreadable(status.unreadable)}';
  }

  /// The Conflicts the list shows, as many as it shows.
  void _countConflicts() => _conflicts = visibleConflicts(
    widget.store,
    LockScope.of(context),
    widget.store.conflicts(),
  ).length;

  @override
  void dispose() {
    _ticker?.cancel();
    _auto?.paired.removeListener(_reread);
    _code.dispose();
    super.dispose();
  }

  void _announce(String text, {VoidCallback? onTap}) =>
      AnnouncementsScope.of(context)?.announce(text, onTap: onTap);

  Future<void> _openConflicts(NavigatorState navigator) async {
    // Held here: the announcement may be tapped after this screen left.
    final store = widget.store;
    await navigator.push(
      MaterialPageRoute<void>(builder: (_) => ConflictsScreen(store: store)),
    );
    if (!mounted) return;
    setState(_countConflicts);
  }

  /// Whether it is the owner, before everything here goes to another
  /// Device: the Notes of locked Areas, and the recovery key, which sets
  /// a new PIN (obf-1427). True at once while no PIN is set.
  Future<bool> _owner(String title) async {
    final lock = LockScope.of(context);
    return lock == null || await confirmOwner(context, lock, title: title);
  }

  /// Shows this Device's code until the user comes back; on the first
  /// start, until a sync went through and the user goes on, or the user
  /// turned the Device asking away.
  Future<void> _showCode() async {
    if (!await _owner(context.t.syncShowCode) || !mounted) return;
    final store = widget.store;
    final navigator = Navigator.of(context);
    final first = widget.firstStart;
    final start =
        widget.host ?? SyncWaysScope.of(context)?.host ?? startPairingHost;
    var synced = false;
    var declined = false;
    late final Route<void> route;
    route = MaterialPageRoute<void>(
      builder: (context) => HostScreen(
        store: store,
        title: context.t.hostTitle,
        start: start,
        onSession: first ? (_) => synced = true : null,
        onContinue: first ? navigator.pop : null,
        onDeclined: first
            ? () {
                declined = true;
                if (route.isCurrent) navigator.pop();
              }
            : null,
      ),
    );
    await navigator.push(route);
    if (!mounted) return;
    if (first && (synced || declined)) {
      navigator.pop(synced);
      return;
    }
    setState(() {
      _paired = store.pairedDevices();
      _countConflicts();
    });
  }

  /// Takes a photo of the other Device's screen and reads the code in it.
  Future<void> _scan() async {
    final photos = PhotoScope.of(context);
    final pairing = PairingScope.of(context);
    final photo = await photos.takePhoto();
    if (!mounted || photo == null) return;
    final code = await pairing.readQr(photo);
    if (!mounted) return;
    if (code == null ||
        (decodePairCode(code) == null && !pairCodeNeedsUpdate(code))) {
      announceCodeNotRead(context);
      return;
    }
    _code.text = code;
    await _sync();
  }

  /// Runs [attempt], and again after each of [SyncScreen.retryWaits]
  /// while it breaks off ([brokeOff], obf-1170); anything else, or the
  /// last break-off, is thrown at once.
  Future<SyncResult> _joinTrying(Future<SyncResult> Function() attempt) async {
    final waits = widget.retryWaits.iterator;
    while (true) {
      try {
        return await attempt();
      } on Object catch (e) {
        if (!brokeOff(e) || !waits.moveNext()) rethrow;
        await Future<void>.delayed(waits.current);
        // Left meanwhile: no new session for a page that is gone.
        if (!mounted) rethrow;
      }
    }
  }

  Future<void> _sync() async {
    final t = context.t;
    final info = decodePairCode(_code.text);
    if (info == null) {
      setState(() => _codeInvalid = true);
      return;
    }
    if (!await _owner(t.syncJoin) || !mounted) return;
    final pairing = PairingScope.of(context);
    final join = widget.join ?? SyncWaysScope.of(context)?.join ?? lanSync;
    // Syncing by hand ends a pause Abort began on the page Running
    // (obf-1078), as on the desktop.
    AutoSyncScope.of(context)?.goOn();
    // Its end marks the tap that began it once more (obf-1204).
    final tap = TapMarks.work(context);
    setState(() {
      _codeInvalid = false;
      _busy = true;
      _waitingOn = confirmOnText(t, widget.store, info);
    });
    var synced = false;
    // Whether the join itself is what threw, its tries used up.
    var joining = false;
    try {
      final name = await pairing.deviceName();
      joining = true;
      final result = await _joinTrying(
        () => join(widget.store, info, name: name),
      );
      joining = false;
      tap.done();
      if (!mounted) return;
      // The root navigator outlives this screen: an announcement may be
      // tapped after leaving it.
      final navigator = Navigator.of(context, rootNavigator: true);
      final announcements = AnnouncementsScope.of(context);
      final brought = [
        t.syncCameIn(result.session.name, result.session.applied.length),
      ];
      final shared = result.session.sharedArea == null
          ? null
          : Places(widget.store).areaById(result.session.sharedArea ?? '');
      if (shared != null) {
        // Who shared it, as their Profile shows (ADR 0017).
        final person = widget.store
            .grantsOf(shared.id)
            ?.personOf(result.session.peer);
        final who = person == null
            ? result.session.name
            : profileDisplayName(t, widget.store.personShown(person).name);
        brought.add(t.sharedWithYou(who, areaName(t, shared)));
      }
      announceDoneWith(
        announcements,
        navigator,
        t.hostSyncDone,
        brought.join('\n'),
      );
      announceRefusedWith(
        t,
        announcements,
        navigator,
        result.session.report.refusedCount,
      );
      final conflicts = visibleConflicts(
        widget.store,
        LockScope.of(context),
        result.session.conflicts,
      ).length;
      if (conflicts > 0) {
        _announce(
          t.hostConflicts(conflicts),
          onTap: () => _openConflicts(navigator),
        );
      }
      _code.clear();
      synced = true;
    } on Object catch (e) {
      tap.done(failed: true);
      // Whatever else broke on the way: nothing half-taken stays.
      if (!mounted) return;
      if (joining && brokeOff(e)) {
        // Tried again already: what to do, and no report for the
        // developer, who could do nothing with it (obf-1170).
        AnnouncementsScope.of(context)
            ?.announce('${t.syncStopped} ${t.syncStoppedFix}');
      } else {
        announceSyncFailed(
          context,
          e,
          text: t.syncNotDone,
          title: t.syncNotDoneTitle,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _waitingOn = null;
          _paired = widget.store.pairedDevices();
          _countConflicts();
        });
        AutoSyncScope.of(context)?.devicesChanged();
      }
    }
    // Two Profiles changed by the user met: asked once, right here.
    if (mounted && widget.store.profileQuestion != null) {
      await askWhichProfile(context, widget.store);
    }
    // The first start goes on, or back to its first screen.
    if (mounted && widget.firstStart) Navigator.of(context).pop(synced);
  }

  void _forget(PairedDevice device) {
    widget.store.forgetDevice(device.id);
    setState(() => _paired = widget.store.pairedDevices());
    AutoSyncScope.of(context)?.devicesChanged();
  }

  void _setAuto(PairedDevice device, bool on) {
    widget.store.setAutoSync(device.id, on);
    setState(() {});
    AutoSyncScope.of(context)?.devicesChanged();
  }

  /// The shared folder: picked or not, how its last sync went, and the
  /// way to forget it.
  List<Widget> _folder(AppLocalizations t, DateFormat when) {
    final folder = widget.store.syncFolder;
    return [
      const SizedBox(height: 16),
      Text(t.folderTitle, style: sectionHeading(context)),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(t.folderIntro),
      ),
      if (folder == null)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const ValueKey('pick-folder'),
            onPressed: _pickFolder,
            icon: besideWords(context, const Icon(Icons.folder_open_outlined)),
            label: ActionWords(Icons.folder_open_outlined, Text(t.folderPick)),
          ),
        )
      else
        ControlBelow(
          key: const ValueKey('folder'),
          padding: const EdgeInsets.symmetric(vertical: 8),
          leading: const Icon(Icons.folder_shared_outlined),
          title: Text(_folderName ?? ''),
          subtitle: Text(_folderStatus(t, when)),
          control: TextButton(
            key: const ValueKey('forget-folder'),
            onPressed: _folderBusy ? null : _forgetFolder,
            child: ActionWords(Icons.link_off, Text(t.folderForget)),
          ),
        ),
    ];
  }

  /// Writes a bundle for the chosen Device, or of everything, and offers
  /// it to the app the user picks; nothing is written when there is
  /// nothing new for that Device.
  Future<void> _sendBundle() async {
    final t = context.t;
    final bundles = BundleScope.of(context);
    final store = widget.store;
    final device = _bundleFor;
    final since = device == null ? const <String, int>{} : store.heldBy(device);
    final nothing = device != null && store.isSharedPeer(device)
        ? store.entriesFor(device, since).isEmpty
        : store.entriesSince(since).isEmpty;
    if (nothing) {
      _announce(t.bundleNothingToSend);
      return;
    }
    if (!await _owner(t.bundleSend) || !mounted) return;
    setState(() => _bundleBusy = true);
    try {
      final path = await bundles.exportPath(
        bundleFileName(store.clock().toLocal()),
      );
      if (!mounted) return;
      if (path == null) {
        announceBundleNotSent(context, 'bundle: no path to write the file to');
        return;
      }
      // Its end marks the tap that began it once more (obf-1204).
      await TapMarks.track(
        context,
        writeBundle(store, path, forDevice: device),
      );
      final shared = await bundles.share(path);
      if (!mounted) return;
      if (shared == ShareOutcome.noApp) {
        announceBundleNotSent(
          context,
          'bundle: no app took the file',
          noApp: true,
        );
      }
    } on Object catch (e) {
      if (!mounted) return;
      announceBundleNotSent(context, '$e');
    } finally {
      if (mounted) setState(() => _bundleBusy = false);
    }
  }

  /// Imports a bundle the user picks.
  Future<void> _importBundle() async {
    final path = await BundleScope.of(context).pick();
    if (!mounted || path == null) return;
    setState(() => _bundleBusy = true);
    final conflicts = await openReceivedFile(context, widget.store, path);
    if (!mounted) return;
    if (widget.store.profileQuestion != null) {
      await askWhichProfile(context, widget.store);
      if (!mounted) return;
    }
    if (conflicts > 0) {
      // The root navigator outlives this screen: the announcement may be
      // tapped after leaving it.
      final navigator = Navigator.of(context, rootNavigator: true);
      _announce(
        context.t.hostConflicts(conflicts),
        onTap: () => _openConflicts(navigator),
      );
    }
    setState(() {
      _bundleBusy = false;
      _countConflicts();
    });
  }

  /// The bundle file: for which paired Device, or everything, and the
  /// ways to send one and to import one.
  List<Widget> _bundle(AppLocalizations t) {
    // A Device forgotten meanwhile is no choice any more.
    final chosen = _paired.any((d) => d.id == _bundleFor) ? _bundleFor : null;
    return [
      const SizedBox(height: 16),
      Text(t.bundleTitle, style: sectionHeading(context)),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(t.bundleIntro),
      ),
      Text(t.bundleFor),
      // Device names are the user's own: radio buttons (UI laws,
      // "Dialogs and pages"); "" stands for everything.
      RadioColumn<String>(
        key: const ValueKey('bundle-for'),
        value: chosen ?? '',
        options: [
          for (final device in _paired)
            RadioOption(
              key: ValueKey('bundle-for-${device.id}'),
              value: device.id,
              title: Text(device.name),
            ),
          RadioOption(
            key: const ValueKey('bundle-for-everything'),
            value: '',
            title: Text(t.bundleEverything),
          ),
        ],
        onChanged: _bundleBusy
            ? null
            : (id) => setState(() => _bundleFor = id.isEmpty ? null : id),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('send-bundle'),
            onPressed: _bundleBusy ? null : _sendBundle,
            icon: besideWords(context, const Icon(Icons.send_outlined)),
            label: ActionWords(Icons.send_outlined, Text(t.bundleSend)),
          ),
          OutlinedButton.icon(
            key: const ValueKey('import-bundle'),
            onPressed: _bundleBusy ? null : _importBundle,
            icon: besideWords(
              context,
              const Icon(Icons.file_download_outlined),
            ),
            label: ActionWords(
              Icons.file_download_outlined,
              Text(t.bundleImport),
            ),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final canScan = PhotoScope.of(context).available;
    final when = numericDate(Localizations.localeOf(context).toString())
        .add_Hm();
    return Scaffold(
      appBar: pageBar(
        context,
        title: widget.firstStart ? t.firstStartDevice : t.syncTitle,
      ),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 8, 16, 24),
        ),
        children: [
          Text(t.syncJoinIntro),
          const SizedBox(height: 16),
          if (canScan)
            FilledButton.icon(
              key: const ValueKey('scan'),
              onPressed: _busy ? null : _scan,
              icon: besideWords(context, const Icon(Icons.qr_code_scanner)),
              label: ActionWords(Icons.qr_code_scanner, Text(t.syncScan)),
            ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('code'),
            controller: _code,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.none,
            decoration: InputDecoration(
              labelText: t.syncCodeLabel,
              border: const OutlineInputBorder(),
              errorText: _codeInvalid ? invalidCodeText(t, _code.text) : null,
            ),
            onChanged: (_) {
              if (_codeInvalid) setState(() => _codeInvalid = false);
            },
            onSubmitted: (_) => _sync(),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: _busy
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Text(_waitingOn ?? t.syncSyncing),
                    ],
                  )
                : OutlinedButton(
                    key: const ValueKey('join'),
                    onPressed: _sync,
                    child: ActionWords(
                      Icons.devices_outlined,
                      Text(t.syncJoin),
                    ),
                  ),
          ),
          const SizedBox(height: 16),
          Text(t.syncShowIntro),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('show-code'),
              onPressed: _busy ? null : _showCode,
              icon: besideWords(context, const Icon(Icons.qr_code_2)),
              label: ActionWords(Icons.qr_code_2, Text(t.syncShowCode)),
            ),
          ),
          if (!widget.firstStart) ..._rest(t, when),
        ],
      ),
    );
  }

  /// Whether the paired [device] is on the network now (obf-1298), as
  /// the app's automatic sync knows; without one, only when it synced
  /// within [reachWindow].
  bool reachable(PairedDevice device) =>
      _auto?.reachable(device) ??
      widget.store.clock().difference(device.lastSync) < reachWindow;

  /// Everything past the ways to pair, which the first start leaves
  /// out.
  List<Widget> _rest(AppLocalizations t, DateFormat when) => [
    const SizedBox(height: 16),
    // In the accent with a chevron: it opens the Conflicts (obf-1108).
    ListTile(
      key: const ValueKey('conflicts'),
      contentPadding: EdgeInsets.zero,
      iconColor: Theme.of(context).colorScheme.primary,
      leading: const Icon(Icons.sync_problem_outlined),
      title: Text(
        t.conflictsTitle,
        style: TextStyle(color: Theme.of(context).colorScheme.primary),
      ),
      trailing: const Icon(Icons.chevron_right),
      subtitle: Text(t.conflictsEntry(_conflicts)),
      onTap: () => _openConflicts(Navigator.of(context)),
    ),
    const SizedBox(height: 8),
    Text(t.pairedDevicesTitle, style: sectionHeading(context)),
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(_paired.isEmpty ? t.pairedNone : t.syncAutoIntro),
    ),
    for (final device in _paired) ...[
      ControlBelow(
        padding: const EdgeInsets.symmetric(vertical: 8),
        leading: Icon(
          device.shared ? Icons.people_outline : Icons.devices_outlined,
        ),
        title: Text(device.name),
        subtitle: Text(
          [
            if (device.shared) t.pairedPerson,
            pairedStatus(t, device, widget.store.clock(), reachable(device)),
          ].join('\n'),
        ),
        control: Wrap(
          spacing: 8,
          children: [
            Spotlight(
              id: 'sync-now',
              on: identical(device, _paired.first),
              child: TextButton.icon(
                key: ValueKey('sync-now-${device.id}'),
                // Only a Device that hosts can be joined, and only while
                // it is found.
                onPressed:
                    _auto == null ||
                        !reachable(device) ||
                        device.fingerprint.length != 64 ||
                        (_auto?.asked(device.id) ?? false)
                    ? null
                    : () => _auto?.syncNow(device.id),
                icon: besideWords(context, const Icon(Icons.sync)),
                label: ActionWords(
                  Icons.sync,
                  Text(
                    (_auto?.asked(device.id) ?? false)
                        ? t.syncSyncing
                        : t.pairedSyncNow,
                  ),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => _forget(device),
              icon: besideWords(context, const Icon(Icons.link_off)),
              label: ActionWords(Icons.link_off, Text(t.forgetDevice)),
            ),
          ],
        ),
      ),
      // Only a Device that hosts can be found and synced with.
      if (device.fingerprint.isNotEmpty)
        SwitchBelow(
          switchKey: ValueKey('auto-${device.id}'),
          // In line with the Device's name above.
          padding: const EdgeInsetsDirectional.fromSTEB(40, 0, 0, 8),
          title: Text(t.syncAutomatically),
          value: widget.store.autoSyncOn(device.id),
          onChanged: (on) => _setAuto(device, on),
        ),
      // Where a VPN reaches one's own Device (#267), while Ask is
      // switched on (#333); another person's is reached on the local
      // network only.
      if (_askOn && device.fingerprint.isNotEmpty && !device.shared)
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(40, 0, 0, 8),
          child: HandAddressField(
            key: ValueKey('address-${device.id}'),
            store: widget.store,
            device: device.id,
          ),
        ),
    ],
    if (FolderScope.of(context).available) ..._folder(t, when),
    if (BundleScope.of(context).available) ..._bundle(t),
    const SizedBox(height: 16),
    Text(t.syncSettingsStay),
  ];
}

/// The address by hand of the paired Device [device] (#267, ADR 0003),
/// such as its Tailscale name, which sync tries when the local network
/// does not find it. A valid address
/// is kept as it is typed, an empty field removes it; one that is none
/// keeps the address before and says why under the field once the field
/// is left or submitted.
class HandAddressField extends StatefulWidget {
  final Store store;
  final String device;

  const HandAddressField({
    super.key,
    required this.store,
    required this.device,
  });

  @override
  State<HandAddressField> createState() => _HandAddressFieldState();
}

class _HandAddressFieldState extends State<HandAddressField> {
  late final _text = TextEditingController(
    text: widget.store.handAddress(widget.device)?.text ?? '',
  );
  final _focus = FocusNode();
  String? _error;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_left);
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_left)
      ..dispose();
    _text.dispose();
    super.dispose();
  }

  void _left() {
    if (!_focus.hasFocus) _check();
  }

  void _changed(String typed) {
    final taken = widget.store.setHandAddress(widget.device, typed);
    if (taken && _error != null) setState(() => _error = null);
  }

  /// Says under the field why what is typed is no address.
  void _check() {
    final typed = _text.text;
    final error = widget.store.setHandAddress(widget.device, typed)
        ? null
        : handAddressError(context.t, typed);
    if (error != _error) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return TextField(
      key: const ValueKey('hand-address'),
      controller: _text,
      focusNode: _focus,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.url,
      textCapitalization: TextCapitalization.none,
      onChanged: _changed,
      onSubmitted: (_) => _check(),
      decoration: InputDecoration(
        labelText: t.handAddressLabel,
        helperText: t.handAddressHelp,
        helperMaxLines: 4,
        errorText: _error,
        errorMaxLines: 3,
        border: const OutlineInputBorder(),
      ),
    );
  }
}

/// Why [typed] is no address by hand: its port, when the rest would be
/// one, else that it is none.
String handAddressError(AppLocalizations t, String typed) {
  final text = typed.trim();
  final colon = text.lastIndexOf(':');
  final bracket = text.lastIndexOf(']');
  final host = colon > bracket ? text.substring(0, colon) : null;
  return host != null && host.isNotEmpty && HandAddress.parse(host) != null
      ? t.handAddressBadPort
      : t.handAddressInvalid;
}

/// What a sync that needs an update ([UpdateNotices]) says at the top:
/// which Device needs it, by the name it is paired under where known.
String updateNoticeText(
  AppLocalizations t,
  Store store,
  String source,
  UpdateNeeded where,
) {
  if (source == UpdateNotices.folderSource) return t.folderNeedsUpdate;
  if (source == UpdateNotices.settingsSource) return t.settingsNeedUpdate;
  final name = store.pairedDevice(source)?.name ?? '';
  return switch (where) {
    UpdateNeeded.here when name.isNotEmpty => t.syncUpdateHereWith(name),
    UpdateNeeded.there when name.isNotEmpty => t.syncUpdateThereWith(name),
    UpdateNeeded.here => t.syncFailUpdateHere,
    UpdateNeeded.there => t.syncFailUpdateThere,
  };
}

/// A paired [device]'s line on the Sync page (obf-1298): whether it is
/// [reachable] and when it last synced with this Device, as at [now],
/// such as "Reachable · synced 5 min ago": in minutes within the hour,
/// in hours the same day, then "yesterday" and in days, by the calendar
/// of this Device.
String pairedStatus(
  AppLocalizations t,
  PairedDevice device,
  DateTime now,
  bool reachable,
) {
  final reach = reachable ? t.pairedReachable : t.pairedNotFound;
  return '$reach · ${syncedAgo(t, device.lastSync, now)}';
}

/// When a paired Device last synced with this one, at [last], as at
/// [now] (obf-1298).
String syncedAgo(AppLocalizations t, DateTime last, DateTime now) {
  final since = now.difference(last);
  final minutes = since.inMinutes < 0 ? 0 : since.inMinutes;
  if (minutes < 60) return t.pairedSyncedMinutes(minutes);
  final today = now.toLocal();
  final then = last.toLocal();
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(then.year, then.month, then.day)).inDays;
  return days < 1
      ? t.pairedSyncedHours(since.inHours)
      : t.pairedSyncedDays(days);
}

/// What a joiner says while the Device [info] names may ask its user
/// first (obf-1171): "Confirm on" that Device, by the name it had when
/// paired before, or else the other Device.
String confirmOnText(AppLocalizations t, Store store, PairInfo info) {
  final print = hex(info.fingerprint);
  for (final device in store.pairedDevices()) {
    if (device.name.isNotEmpty &&
        print.isNotEmpty &&
        device.fingerprint.startsWith(print)) {
      return t.syncConfirmOn(device.name);
    }
  }
  return t.syncConfirmOnOther;
}

/// The waits between the three tries of a joined sync that broke off
/// (obf-1170).
const joinRetryWaits = [Duration(seconds: 2), Duration(seconds: 4)];

/// Whether [error] is a sync that broke off on the way (obf-1170): the
/// catch-all [SyncFailure.failed], or anything that is no
/// [SyncException]. Tried again before anything is said; a refusal, a
/// wrong host, a lockout, a no or an update needed is said at once.
bool brokeOff(Object error) =>
    error is! SyncException || error.failure == SyncFailure.failed;

/// Why a sync did not happen and what to do, one sentence each; null
/// for [SyncFailure.cancelled], which the user chose here.
(String, String)? syncFailureWhy(AppLocalizations t, SyncFailure failure) =>
    switch (failure) {
      SyncFailure.notPrivate => (t.syncNotPrivateCause, t.syncNotPrivateFix),
      SyncFailure.unreachable => (t.syncUnreachableCause, t.syncUnreachableFix),
      SyncFailure.wrongHost => (t.syncFailWrongHost, t.syncWrongHostFix),
      SyncFailure.wrongPin => (t.syncWrongPinCause, t.syncWrongPinFix),
      SyncFailure.locked => (t.syncLockedCause, t.syncLockedFix),
      SyncFailure.declined => (t.syncFailDeclined, t.syncDeclinedFix),
      SyncFailure.cancelled => null,
      SyncFailure.updateHere => (t.syncFailUpdateHere, t.updateFix),
      SyncFailure.updateThere => (t.syncFailUpdateThere, t.updateFix),
      SyncFailure.failed => (t.syncBrokeOffCause, t.nothingLostFix),
    };

/// Announces that a sync, or sharing an Area in person, did not go
/// through, in [text]; why and what to do behind the tap, under [title],
/// as [error] says. An invite the user did not confirm only says that
/// nothing was shared.
void announceSyncFailed(
  BuildContext context,
  Object error, {
  required String text,
  required String title,
}) {
  final t = context.t;
  final failure = error is SyncException ? error.failure : SyncFailure.failed;
  final why = syncFailureWhy(t, failure);
  if (why == null) {
    AnnouncementsScope.of(context)?.announce(t.shareCancelled);
    return;
  }
  final (cause, fix) = why;
  announceFailure(
    context,
    text,
    title: title,
    cause: cause,
    fix: fix,
    details: error is SyncException ? 'sync: ${failure.name}' : '$error',
  );
}

/// What the code field says under a [code] that does not join: that it
/// is none, or that it comes from a later version (ADR 0034).
String invalidCodeText(AppLocalizations t, String code) =>
    pairCodeNeedsUpdate(code) ? t.pairCodeNeedsUpdate : t.syncInvalidCode;

/// Announces that no pair code was found in the photo taken; what to do
/// behind the tap.
void announceCodeNotRead(BuildContext context) {
  final t = context.t;
  announceFailure(
    context,
    t.codeNotRead,
    title: t.codeNotReadTitle,
    cause: t.syncNoCode,
    fix: t.syncNoCodeFix,
    details: 'pair code: none in the photo',
  );
}

/// How the app joins a pair code and hosts this Device's code: in an
/// isolate of their own (obf-1163), for every way to the Sync page.
class SyncWaysScope extends InheritedWidget {
  final Join join;
  final StartHosting host;

  const SyncWaysScope({
    super.key,
    required this.join,
    required this.host,
    required super.child,
  });

  /// The app's ways, or null where there are none; read once, so it
  /// does not listen.
  static SyncWaysScope? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SyncWaysScope>();

  @override
  bool updateShouldNotify(SyncWaysScope oldWidget) =>
      join != oldWidget.join || host != oldWidget.host;
}
