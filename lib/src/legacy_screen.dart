import 'dates.dart';

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'app_lock.dart';
import 'auto_sync.dart';
import 'bundle_platform.dart';
import 'failure_dialog.dart';
import 'l10n.dart';
import 'legacy_space_screen.dart';
import 'look.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'system_bars.dart';

/// The name a Legacy Sheet is shared and printed under.
const legacySheetName = 'oldbrainfix-legacy-sheet.pdf';

/// The local setting the core notes a copy handed to a contact's Device
/// under ([legacyOfferSent]): the hash of that copy. The core says it
/// nowhere else yet.
const _sentPrefix = 'legacy:sent:';

/// The Legacy Sheet for [contact] in the app's language, made [at] by
/// the own Profile named [owner] (ADR 0066): the Recovery Sheet's page
/// with texts of its own.
Uint8List legacySheetBytes(
  AppLocalizations t,
  String locale,
  LegacyContact contact, {
  required String owner,
  required String person,
  required String device,
  required DateTime at,
}) {
  final from = owner.isEmpty ? t.profileNoName : owner;
  return recoverySheetPdf(
    RecoverySheet(
      title: t.legacySheetPdfTitle,
      about: [
        t.recoverySheetMade(DateFormat.yMMMMd(locale).add_Hm().format(at)),
        t.legacySheetFrom(from),
        t.legacySheetFor(person, device),
      ],
      intro: [t.legacySheetPdfIntro(from)],
      codeLabel: t.legacySheetKey,
      steps: [t.legacySheetStepOpen(from), t.legacySheetStepRemoved(from)],
    ),
    contact.sheetCode,
  );
}

/// How a Device of another person is shown: by the name it was paired
/// under, else by its key's short code.
String legacyDeviceName(Store store, String device) {
  final name = store.pairedDevice(device)?.name ?? '';
  if (name.isNotEmpty) return name;
  // The device id is the key's fingerprint, whose first eight digits
  // are its short code (`keyCode`).
  return device.length < 8
      ? device
      : '${device.substring(0, 4)}-${device.substring(4, 8)}';
}

/// The person whose Device [device] is, as every screen shows them.
String legacyPersonName(AppLocalizations t, Store store, String? profile) {
  if (profile == null) return t.legacyPersonUnknown;
  final name = store.personShown(profile).name;
  return name.isEmpty ? t.profileNoName : name;
}

/// Where the copy for one Legacy Contact stands, as this Device knows.
sealed class _Status {
  const _Status();
}

/// No copy made here is sealed for them yet.
class _WaitingForBackup extends _Status {
  const _WaitingForBackup();
}

/// The newest copy is for them and goes over when the Devices meet.
class _WaitingToMeet extends _Status {
  const _WaitingToMeet();
}

/// Their Device took the newest copy, of the Backup made [created].
class _Sent extends _Status {
  final DateTime created;
  const _Sent(this.created);
}

/// One Legacy Contact as the page lists it.
typedef _Shown = ({
  LegacyContact contact,
  String person,
  String device,
  _Status status,
});

/// A Device that can be named, as the picker lists it.
typedef _Candidate = ({String device, String person, String name});

/// A copy held here for another person, not opened, as the page lists
/// it (obf-1202).
typedef _Held = ({HeldLegacy held, String person});

/// A Legacy space opened here, as the page lists it, with its person's
/// name.
typedef _Space = ({LegacySpace space, String name});

/// Legacy Contacts (ADR 0066), from the Backups page: the Devices of
/// other people named to open the user's Backups once they are gone,
/// each with how its copy stands, its Legacy Sheet to print or share,
/// and Remove, which asks first; then "Name a Legacy Contact", which
/// picks one of the Devices that can be named. Without Backups set up it
/// says a Legacy copy needs them; while the copy made last is for other
/// contacts than those named now, it offers a Backup.
///
/// Under them, "Legacies you hold" (obf-1202): the copies this Device
/// holds as another person's Legacy Contact, each with Open, which asks
/// for their Legacy Sheet's key, and the spaces opened from them, each
/// with Open and Close, which asks first.
class LegacyContactsScreen extends StatefulWidget {
  final Store store;

  /// Makes a Backup now, the Backups page's own; null where this Device
  /// writes none.
  final Future<void> Function()? backUp;

  /// Where the copies held for others lie, and where the spaces opened
  /// from them go; the app's by default, tests hand in theirs.
  final String? heldDir;
  final String? spacesDir;

  const LegacyContactsScreen({
    super.key,
    required this.store,
    this.backUp,
    this.heldDir,
    this.spacesDir,
  });

  @override
  State<LegacyContactsScreen> createState() => _LegacyContactsScreenState();
}

class _LegacyContactsScreenState extends State<LegacyContactsScreen> {
  var _shown = <_Shown>[];
  var _candidates = <_Candidate>[];
  var _held = <_Held>[];
  var _spaces = <_Space>[];
  String? _heldDir;
  String? _spacesDir;
  var _stale = false;
  var _backingUp = false;
  var _sheetBusy = false;
  var _reloadQueued = false;
  var _loaded = false;

  Store get _store => widget.store;

  @override
  void initState() {
    super.initState();
    // A contact named or removed on another of the user's Devices, or a
    // copy handed over in a sync, shows at once.
    _store.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      final held = widget.heldDir ?? AutoSyncScope.of(context)?.legacy?.held;
      _heldDir = held;
      _spacesDir =
          widget.spacesDir ?? (held == null ? null : legacySpacesBeside(held));
      _reload();
    }
  }

  @override
  void dispose() {
    _store.removeListener(_changed);
    super.dispose();
  }

  /// Reloads once after the store changed, never in the middle of
  /// whatever changed it.
  void _changed() {
    if (_reloadQueued) return;
    _reloadQueued = true;
    scheduleMicrotask(() {
      _reloadQueued = false;
      if (mounted) setState(_reload);
    });
  }

  void _reload() {
    final t = context.t;
    final copy = _store.legacyCopy;
    _Status statusOf(LegacyContact c) {
      if (copy == null || !copy.contacts.contains(c.id)) {
        return const _WaitingForBackup();
      }
      final sent = _store.localSetting('$_sentPrefix${c.device}');
      return sent == copy.hash ? _Sent(copy.created) : const _WaitingToMeet();
    }

    _shown = [
      for (final c in _store.legacyContacts)
        (
          contact: c,
          person: legacyPersonName(t, _store, c.profile),
          device: legacyDeviceName(_store, c.device),
          status: statusOf(c),
        ),
    ];
    _candidates = [
      for (final device in _store.legacyCandidates)
        (
          device: device,
          person: legacyPersonName(t, _store, _store.legacyPersonOf(device)),
          name: legacyDeviceName(_store, device),
        ),
    ];
    _stale = _shown.isNotEmpty && _store.legacyCopyStale;
    final spacesDir = _spacesDir;
    final spaces = spacesDir == null
        ? const <LegacySpace>[]
        : legacySpaces(_store, spacesDir);
    _spaces = [
      for (final space in spaces)
        (
          space: space,
          name: space.name.isEmpty
              ? legacyPersonName(t, _store, space.owner)
              : space.name,
        ),
    ];
    final heldDir = _heldDir;
    _held = [
      if (heldDir != null)
        for (final held in heldLegacies(_store, heldDir))
          // A copy opened shows as its space.
          if (!spaces.any((space) => legacySpaceOf(space, held)))
            (held: held, person: legacyPersonName(t, _store, held.owner)),
    ];
  }

  /// Asks for the Legacy Sheet's key of [held] on a page of its own and
  /// opens the copy into a space, then shows it.
  Future<void> _openHeld(_Held held) async {
    final spacesDir = _spacesDir;
    if (spacesDir == null) return;
    final space = await Navigator.of(context).push<LegacySpace>(
      MaterialPageRoute(
        builder: (_) => LegacyOpenScreen(
          store: _store,
          held: held.held,
          person: held.person,
          spacesDir: spacesDir,
        ),
      ),
    );
    if (!mounted) return;
    setState(_reload);
    if (space == null) return;
    await _enter((
      space: space,
      name: space.name.isEmpty ? held.person : space.name,
    ));
  }

  /// Shows the space [shown] on a page of its own, on its own store.
  Future<void> _enter(_Space shown) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LegacySpaceScreen(
          own: _store,
          space: shown.space,
          name: shown.name,
        ),
      ),
    );
    if (mounted) setState(_reload);
  }

  /// Asks once, then closes the space [shown]: it is deleted here, and
  /// the copy held opens again with the Sheet.
  Future<void> _close(_Space shown) async {
    final t = context.t;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.legacySpaceCloseTitle(legacySpaceTitle(t, shown.name))),
        content: Text(t.legacySpaceCloseText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: ActionWords(Icons.close, Text(t.cancel)),
          ),
          DestructiveButton(
            key: const ValueKey('legacy-space-close-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: ActionWords(Icons.close, Text(t.close)),
          ),
        ],
      ),
    );
    if (!mounted || sure != true) return;
    try {
      closeLegacySpace(_store, shown.space);
    } on FileSystemException catch (e) {
      announceFailure(
        context,
        t.legacySpaceNotClosed,
        title: t.legacySpaceNotClosedTitle,
        cause: t.legacySpaceNotClosedCause,
        fix: t.nothingLostFix,
        details: '$e',
      );
    }
    setState(_reload);
  }

  Widget _heldCard({
    required Key key,
    required String title,
    required String line,
    required Widget open,
    Widget? close,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Embossed(
      key: key,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(line),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [open, ?close]),
            ],
          ),
        ),
      ),
    ),
  );

  /// The copies held for others and the spaces opened from them.
  List<Widget> _legacies(AppLocalizations t) {
    final day = DateFormat.yMMMMd(Localizations.localeOf(context).toString());
    return [
      const SizedBox(height: 24),
      Text(t.legacyHeldTitle, style: sectionHeading(context)),
      const SizedBox(height: 8),
      Text(t.legacyHeldIntro),
      const SizedBox(height: 16),
      for (final shown in _spaces)
        _heldCard(
          key: ValueKey('legacy-space-${shown.space.id}'),
          title: legacySpaceTitle(t, shown.name),
          line: t.legacySpaceOpenedOn(day.format(shown.space.opened.toLocal())),
          open: OutlinedButton.icon(
            key: ValueKey('legacy-space-open-${shown.space.id}'),
            onPressed: () => unawaited(_enter(shown)),
            icon: besideWords(context, const Icon(Icons.folder_open_outlined)),
            label: ActionWords(Icons.folder_open_outlined, Text(t.legacyOpen)),
          ),
          close: TextButton.icon(
            key: ValueKey('legacy-space-close-${shown.space.id}'),
            onPressed: () => unawaited(_close(shown)),
            icon: besideWords(context, const Icon(Icons.close)),
            label: ActionWords(Icons.close, Text(t.close)),
          ),
        ),
      for (final held in _held)
        _heldCard(
          key: ValueKey('legacy-held-${held.held.owner}'),
          title: held.person,
          line: t.legacyHeldBackup(day.format(held.held.created.toLocal())),
          open: OutlinedButton.icon(
            key: ValueKey('legacy-held-open-${held.held.owner}'),
            onPressed: _spacesDir == null
                ? null
                : () => unawaited(_openHeld(held)),
            icon: besideWords(context, const Icon(Icons.lock_open_outlined)),
            label: ActionWords(Icons.lock_open_outlined, Text(t.legacyOpen)),
          ),
        ),
    ];
  }

  /// Whether it is the owner, before someone else is given a way to
  /// open everything, locked Areas included (obf-1427); true at once
  /// while no PIN is set.
  Future<bool> _owner(String title) async {
    final lock = LockScope.of(context);
    return lock == null || await confirmOwner(context, lock, title: title);
  }

  /// Asks which Device to name, in a dialog of its own, and names it.
  Future<void> _name() async {
    final t = context.t;
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.legacyNameTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t.legacyNameText),
              const SizedBox(height: 8),
              for (final c in _candidates)
                ListTile(
                  key: ValueKey('legacy-candidate-${c.device}'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(c.person),
                  subtitle: Text(t.legacyDevice(c.name)),
                  onTap: () => Navigator.of(context).pop(c.device),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: ActionWords(Icons.close, Text(t.cancel)),
          ),
        ],
      ),
    );
    if (!mounted || picked == null) return;
    if (!await _owner(t.legacyNameTitle) || !mounted) return;
    // Still one to name: a sync meanwhile may have named it already.
    if (_store.legacyCandidates.contains(picked)) {
      _store.nameLegacyContact(picked);
    }
    setState(_reload);
  }

  /// Asks once, then removes [shown]: their Sheet opens nothing after
  /// this, and their Device is told to delete its copy.
  Future<void> _remove(_Shown shown) async {
    final t = context.t;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.legacyRemoveTitle(shown.person)),
        content: Text(t.legacyRemoveText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: ActionWords(Icons.close, Text(t.cancel)),
          ),
          DestructiveButton(
            key: const ValueKey('legacy-remove-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: ActionWords(Icons.delete_outline, Text(t.remove)),
          ),
        ],
      ),
    );
    if (!mounted || sure != true) return;
    _store.removeLegacyContact(shown.contact.id);
    setState(_reload);
  }

  Future<void> _backUpNow() async {
    final backUp = widget.backUp;
    if (backUp == null || _backingUp) return;
    setState(() => _backingUp = true);
    try {
      await backUp();
    } finally {
      if (mounted) {
        setState(() {
          _backingUp = false;
          _reload();
        });
      }
    }
  }

  /// Announces that the Legacy Sheet was not printed or shared: that no
  /// app took it when [noApp], else that its file could not be written;
  /// why behind the tap, [details] as the full text.
  void _sheetFailed(String details, {bool noApp = false}) {
    final t = context.t;
    announceFailure(
      context,
      t.legacySheetNotOut,
      title: t.legacySheetNotOutTitle,
      cause: noApp ? t.legacySheetNoApp : t.legacySheetFailedCause,
      fix: noApp ? t.backupSheetNoAppFix : t.nothingLostFix,
      details: details,
    );
  }

  /// Writes the Legacy Sheet of [shown] where the platform shares from
  /// and hands it to the print dialog, or to the app the user picks.
  Future<void> _sheet(_Shown shown, {required bool print}) async {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final bundles = BundleScope.of(context);
    if (!await _owner(t.legacySheetTitle) || !mounted) return;
    setState(() => _sheetBusy = true);
    try {
      final path = await bundles.exportPath(legacySheetName);
      if (!mounted) return;
      if (path == null) {
        _sheetFailed('legacy sheet: no path to write the file to');
        return;
      }
      File(path).writeAsBytesSync(
        legacySheetBytes(
          t,
          locale,
          shown.contact,
          owner: _store.ownProfile?.name ?? '',
          person: shown.person,
          device: shown.device,
          at: _store.clock().toLocal(),
        ),
        flush: true,
      );
      final handed = print
          ? await bundles.print(path, legacySheetName)
          : await bundles.share(path, type: 'application/pdf') !=
                ShareOutcome.noApp;
      if (!mounted) return;
      if (!handed) {
        _sheetFailed('legacy sheet: no app took the file', noApp: true);
      }
    } on FileSystemException catch (e) {
      if (mounted) _sheetFailed('$e');
    } finally {
      if (mounted) setState(() => _sheetBusy = false);
    }
  }

  String _status(AppLocalizations t, DateFormat when, _Status status) =>
      switch (status) {
        _WaitingForBackup() => t.legacyWaitingForBackup,
        _WaitingToMeet() => t.legacyWaitingToMeet,
        _Sent(:final created) => t.legacySent(when.format(created.toLocal())),
      };

  Widget _contact(AppLocalizations t, DateFormat when, _Shown shown) {
    final id = shown.contact.id;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Embossed(
        key: ValueKey('legacy-contact-$id'),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(shown.person, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(t.legacyDevice(shown.device)),
                Text(_status(t, when, shown.status)),
                const SizedBox(height: 12),
                Text(t.legacySheetTitle, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(t.legacySheetIntro),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: ValueKey('legacy-sheet-print-$id'),
                      onPressed: _sheetBusy
                          ? null
                          : () => _sheet(shown, print: true),
                      icon: besideWords(
                        context,
                        const Icon(Icons.print_outlined),
                      ),
                      label: ActionWords(
                        Icons.print_outlined,
                        Text(t.backupSheetPrint),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: ValueKey('legacy-sheet-share-$id'),
                      onPressed: _sheetBusy
                          ? null
                          : () => _sheet(shown, print: false),
                      icon: besideWords(
                        context,
                        const Icon(Icons.share_outlined),
                      ),
                      label: ActionWords(
                        Icons.share_outlined,
                        Text(t.backupSheetShare),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: ValueKey('legacy-remove-$id'),
                    onPressed: () => unawaited(_remove(shown)),
                    icon: besideWords(
                      context,
                      const Icon(Icons.person_remove_outlined),
                    ),
                    label: ActionWords(
                      Icons.person_remove_outlined,
                      Text(t.remove),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final when = numericDate(Localizations.localeOf(context).toString())
        .add_Hm();
    return Scaffold(
      appBar: pageBar(context, title: t.legacyTitle),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 8, 16, 24),
        ),
        children: [
          Text(t.legacyIntro),
          const SizedBox(height: 16),
          if (!_store.backupsSetUp) ...[
            Text(t.legacyNoBackups, key: const ValueKey('legacy-no-backups')),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('legacy-set-up-backups'),
                // This page opens from the Backups page, which sets
                // them up.
                onPressed: () => Navigator.of(context).pop(),
                icon: besideWords(context, const Icon(Icons.backup_outlined)),
                label: ActionWords(
                  Icons.backup_outlined,
                  Text(t.legacySetUpBackups),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ] else if (_stale) ...[
            Text(t.legacyStale, key: const ValueKey('legacy-stale')),
            if (widget.backUp != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: _backingUp
                    ? Text(t.backupWorking)
                    : OutlinedButton.icon(
                        key: const ValueKey('legacy-backup-now'),
                        onPressed: _backUpNow,
                        icon: besideWords(
                          context,
                          const Icon(Icons.backup_outlined),
                        ),
                        label: ActionWords(
                          Icons.backup_outlined,
                          Text(t.backupNow),
                        ),
                      ),
              ),
            ],
            const SizedBox(height: 16),
          ],
          for (final shown in _shown) _contact(t, when, shown),
          if (_candidates.isEmpty)
            Text(
              t.legacyNoCandidates,
              key: const ValueKey('legacy-no-candidates'),
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const ValueKey('legacy-name'),
                onPressed: () => unawaited(_name()),
                icon: besideWords(
                  context,
                  const Icon(Icons.person_add_alt_1_outlined),
                ),
                label: ActionWords(
                  Icons.person_add_alt_1_outlined,
                  Text(t.legacyNameTitle),
                ),
              ),
            ),
          if (_held.isNotEmpty || _spaces.isNotEmpty) ..._legacies(t),
        ],
      ),
    );
  }
}
