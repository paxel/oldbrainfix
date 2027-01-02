import 'dates.dart';

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'app_lock.dart';
import 'auto_sync.dart';
import 'backup_notes_screen.dart';
import 'bundle_platform.dart';
import 'failure_dialog.dart';
import 'folder_platform.dart';
import 'l10n.dart';
import 'legacy_screen.dart';
import 'look.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'secret_field.dart';
import 'system_bars.dart';
import 'tap_mark.dart';

/// [backupPassKey] in an isolate of its own, so the screen keeps
/// moving while Argon2id works.
Future<Uint8List> isolatePassKey(
  String passphrase,
  BackupKdf kdf,
  List<int> salt,
) => Isolate.run(() => backupPassKey(passphrase, kdf, salt));

/// The name the Recovery Sheet is shared and printed under.
const recoverySheetName = 'oldbrainfix-recovery-sheet.pdf';

/// The Recovery Sheet for [code] in the app's language, made [at] for
/// the own Profile named [profile].
Uint8List recoverySheetBytes(
  AppLocalizations t,
  String locale,
  String code, {
  required String profile,
  required DateTime at,
}) => recoverySheetPdf(
  RecoverySheet(
    title: t.recoverySheetPdfTitle,
    about: [
      t.recoverySheetMade(DateFormat.yMMMMd(locale).add_Hm().format(at)),
      t.recoverySheetProfile(profile.isEmpty ? t.profileNoName : profile),
    ],
    intro: [t.recoverySheetPdfIntro],
    codeLabel: t.recoverySheetKey,
    steps: [t.recoverySheetStepRestore, t.recoverySheetStepSettings],
  ),
  code,
);

/// Backups, from the Profile page (ADR 0010, 0016): set up once with a
/// passphrase, which makes the Recovery Sheet to print or share at once
/// and again later, or taken from another of the user's Devices in a
/// sync, as the backup key belongs to the Profile; then the opt-in to
/// keep the newest one in the user's Google account where the platform
/// has one, the folder they go into, the weekly switch, "Back up now"
/// and how the last one went; the Legacy Contacts (ADR 0066), on a page
/// of their own; and "Open a Backup…" to take Notes back from one
/// (#285). What happened, or why not, is announced at the top.
class BackupScreen extends StatefulWidget {
  final Store store;

  /// The passphrase's cost; tests hand in a cheap one.
  final BackupKdf kdf;

  /// How the passphrase's key is derived; in an isolate by default.
  final PassKeyDeriver derive;

  /// Where the Legacy copy of each Backup goes; the app's by default,
  /// tests hand in one.
  final String? legacyDir;

  const BackupScreen({
    super.key,
    required this.store,
    this.kdf = BackupKdf.standard,
    this.derive = isolatePassKey,
    this.legacyDir,
  });

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  final _passphrase = TextEditingController();
  final _again = TextEditingController();
  String? _passError;
  String? _againError;
  var _settingUp = false;
  var _backingUp = false;
  var _sheetBusy = false;
  String? _folderName;
  var _named = false;

  /// How many Legacy Contacts are named, read again on the way back from
  /// their page.
  var _legacyCount = 0;

  /// The directory Auto Backup takes the newest Backup from, where the
  /// platform has one.
  String? _autoDir;

  /// Whether the newest Backup there is too large for Google to take.
  var _autoTooBig = false;

  Store get _store => widget.store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_named) {
      _named = true;
      _legacyCount = _store.legacyContacts.length;
      unawaited(_nameFolder());
      unawaited(_findAutoDir());
    }
  }

  @override
  void dispose() {
    _passphrase.dispose();
    _again.dispose();
    super.dispose();
  }

  /// Announces that the Recovery Sheet was not printed or shared: that
  /// no app took it when [noApp], else that its file could not be
  /// written; why behind the tap, [details] as the full text.
  void _sheetFailed(String details, {bool noApp = false}) {
    final t = context.t;
    announceFailure(
      context,
      t.backupSheetNotOut,
      title: t.backupSheetNotOutTitle,
      cause: noApp ? t.backupSheetNoApp : t.backupSheetFailedCause,
      fix: noApp ? t.backupSheetNoAppFix : t.nothingLostFix,
      details: details,
    );
  }

  Future<void> _nameFolder() async {
    final folder = _store.backupFolder;
    if (folder == null) return;
    final name = await FolderScope.of(context).displayName(folder);
    if (!mounted) return;
    setState(() => _folderName = name);
  }

  Future<void> _findAutoDir() async {
    final dir = await FolderScope.of(context).autoBackupDir();
    if (!mounted) return;
    setState(() {
      _autoDir = dir;
      _autoTooBig = _tooBig(dir);
    });
  }

  /// Whether a Backup in [dir] is larger than Auto Backup takes.
  static bool _tooBig(String? dir) {
    if (dir == null) return false;
    try {
      return Directory(dir).listSync().whereType<File>().any(
        (f) =>
            f.path.endsWith('.$backupExtension') &&
            f.lengthSync() > autoBackupQuotaBytes,
      );
    } on FileSystemException {
      return false;
    }
  }

  /// Opts in to Auto Backup, with a Backup there at once, or out of it,
  /// the one there removed.
  Future<void> _setAuto(bool on) async {
    final folders = FolderScope.of(context);
    final dir = _autoDir;
    if (dir == null) return;
    setState(() => _store.autoBackupOn = on);
    await folders.setAutoBackup(on);
    if (!mounted) return;
    AutoSyncScope.of(context)?.devicesChanged();
    if (on) {
      await _backUp();
      return;
    }
    final copy = LocalBackupFolder(dir);
    try {
      for (final name in await copy.list()) {
        await copy.delete(name);
      }
    } on FileSystemException {
      // Nothing there to take: the agent backs up nothing now anyway.
    }
    if (mounted) setState(() => _autoTooBig = false);
  }

  /// Whether it is the owner, before the page hands out or replaces
  /// what sets a new PIN (obf-1427); true at once while no PIN is set.
  Future<bool> _owner(String title) async {
    final lock = LockScope.of(context);
    return lock == null || await confirmOwner(context, lock, title: title);
  }

  Future<void> _setUp() async {
    final t = context.t;
    final passphrase = _passphrase.text;
    final short = passphrase.trim().length < minPassphraseLength;
    final mismatch = !short && passphrase != _again.text;
    setState(() {
      _passError = short ? t.backupPassphraseShort : null;
      _againError = mismatch ? t.backupPassphraseMismatch : null;
    });
    if (short || mismatch) return;
    if (!await _owner(t.backupSetUp) || !mounted) return;
    setState(() => _settingUp = true);
    try {
      await setUpBackups(
        _store,
        passphrase,
        kdf: widget.kdf,
        derive: widget.derive,
      );
    } finally {
      if (mounted) setState(() => _settingUp = false);
    }
    if (!mounted) return;
    _passphrase.clear();
    _again.clear();
    AutoSyncScope.of(context)?.devicesChanged();
  }

  /// Writes the Recovery Sheet where the platform shares from and hands
  /// it to the print dialog, or to the app the user picks.
  Future<void> _sheet({required bool print}) async {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final bundles = BundleScope.of(context);
    final code = _store.recoveryCode;
    if (code == null) return;
    if (!await _owner(t.backupSheetTitle) || !mounted) return;
    setState(() => _sheetBusy = true);
    try {
      final path = await bundles.exportPath(recoverySheetName);
      if (!mounted) return;
      if (path == null) {
        _sheetFailed('recovery sheet: no path to write the file to');
        return;
      }
      File(path).writeAsBytesSync(
        recoverySheetBytes(
          t,
          locale,
          code,
          profile: _store.ownProfile?.name ?? '',
          at: _store.clock().toLocal(),
        ),
        flush: true,
      );
      final handed = print
          ? await bundles.print(path, recoverySheetName)
          : await bundles.share(path, type: 'application/pdf') !=
                ShareOutcome.noApp;
      if (!mounted) return;
      if (!handed) {
        _sheetFailed('recovery sheet: no app took the file', noApp: true);
      }
    } on FileSystemException catch (e) {
      if (mounted) _sheetFailed('$e');
    } finally {
      if (mounted) setState(() => _sheetBusy = false);
    }
  }

  /// Picks the folder and writes the first Backup into it at once.
  Future<void> _pickFolder() async {
    final folders = FolderScope.of(context);
    final picked = await folders.pick();
    if (!mounted || picked == null) return;
    _store.backupFolder = picked;
    final name = await folders.displayName(picked);
    if (!mounted) return;
    setState(() => _folderName = name);
    AutoSyncScope.of(context)?.devicesChanged();
    await _backUp();
  }

  void _setWeekly(bool on) {
    setState(() => _store.backupsWeekly = on);
    AutoSyncScope.of(context)?.devicesChanged();
  }

  Future<void> _backUp() async {
    final t = context.t;
    final folder = _store.backupFolder;
    final auto = _store.autoBackupOn ? _autoDir : null;
    if ((folder == null && auto == null) || _backingUp) return;
    final folders = FolderScope.of(context);
    final work =
        AutoSyncScope.of(context)?.workDir ?? Directory.systemTemp.path;
    final legacy = widget.legacyDir ?? AutoSyncScope.of(context)?.legacy?.own;
    setState(() => _backingUp = true);
    try {
      // Its end marks the tap that began it once more (obf-1204).
      await TapMarks.track(
        context,
        backUpNow(
          _store,
          folder == null ? null : folders.openBackups(folder),
          work,
          autoBackup: auto == null ? null : LocalBackupFolder(auto),
          legacyDir: legacy,
        ),
      );
      // Shown as the last Backup below: no announcement (UI laws).
    } on Object catch (e) {
      // Kept as the status below as well.
      if (mounted) {
        announceFailure(
          context,
          t.backupNotWritten,
          title: t.backupNotWrittenTitle,
          cause: t.backupFailedCause,
          fix: t.backupFailedFix,
          details: '$e',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _backingUp = false;
          _autoTooBig = _tooBig(_autoDir);
        });
      }
    }
  }

  String _status(AppLocalizations t, DateFormat when) {
    if (_backingUp) return t.backupWorking;
    final failed = _store.backupFailed;
    if (failed != null) return t.backupFailedAt(when.format(failed.toLocal()));
    final last = _store.lastBackup;
    return last == null
        ? t.backupNotYet
        : t.backupLast(when.format(last.toLocal()));
  }

  /// Opens the Legacy Contacts, with "Back up now" where this Device
  /// writes Backups.
  Future<void> _openLegacy() async {
    final writes = _store.backupFolder != null || _store.autoBackupOn;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LegacyContactsScreen(
          store: _store,
          backUp: writes ? _backUp : null,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _legacyCount = _store.legacyContacts.length);
  }

  /// The Legacy Contacts' card: what they are, how many are named, and
  /// the way to their page.
  Widget _legacyCard(AppLocalizations t) => _Card(
    title: t.legacyTitle,
    children: [
      Text(t.backupLegacyIntro),
      const SizedBox(height: 4),
      Text(t.backupLegacyCount(_legacyCount)),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: const ValueKey('legacy-open'),
          onPressed: () => unawaited(_openLegacy()),
          icon: besideWords(context, const Icon(Icons.people_outline)),
          label: ActionWords(Icons.people_outline, Text(t.backupLegacyOpen)),
        ),
      ),
    ],
  );

  List<Widget> _setUpForm(AppLocalizations t) => [
    Text(t.backupSetUpElsewhere),
    const SizedBox(height: 12),
    SecretField(
      name: 'passphrase',
      controller: _passphrase,
      enabled: !_settingUp,
      decoration: InputDecoration(
        labelText: t.backupPassphrase,
        helperText: t.backupPassphraseHint,
        helperMaxLines: 2,
        errorText: _passError,
        border: const OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 12),
    SecretField(
      name: 'passphrase-again',
      controller: _again,
      enabled: !_settingUp,
      decoration: InputDecoration(
        labelText: t.backupPassphraseAgain,
        errorText: _againError,
        border: const OutlineInputBorder(),
      ),
      onSubmitted: (_) => _setUp(),
    ),
    const SizedBox(height: 12),
    Align(
      alignment: Alignment.centerRight,
      child: _settingUp
          ? _Busy(t.backupSettingUp)
          : FilledButton(
              key: const ValueKey('set-up'),
              onPressed: _setUp,
              child: ActionWords(Icons.backup_outlined, Text(t.backupSetUp)),
            ),
    ),
  ];

  List<Widget> _setUpDone(AppLocalizations t, DateFormat when) {
    final folders = FolderScope.of(context);
    final folder = _store.backupFolder;
    return [
      _Card(
        title: t.backupSheetTitle,
        children: [
          Text(t.backupSheetIntro),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('sheet-print'),
                onPressed: _sheetBusy ? null : () => _sheet(print: true),
                icon: besideWords(context, const Icon(Icons.print_outlined)),
                label: ActionWords(
                  Icons.print_outlined,
                  Text(t.backupSheetPrint),
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('sheet-share'),
                onPressed: _sheetBusy ? null : () => _sheet(print: false),
                icon: besideWords(context, const Icon(Icons.share_outlined)),
                label: ActionWords(
                  Icons.share_outlined,
                  Text(t.backupSheetShare),
                ),
              ),
            ],
          ),
        ],
      ),
      _legacyCard(t),
      if (_autoDir != null)
        _Card(
          title: t.backupAutoTitle,
          children: [
            SwitchBelow(
              switchKey: const ValueKey('backup-auto'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              title: Text(t.backupAutoSwitch),
              subtitle: Text(t.backupAutoDetail),
              value: _store.autoBackupOn,
              onChanged: _backingUp ? null : _setAuto,
            ),
            if (_store.autoBackupOn && _autoTooBig)
              Text(
                t.backupAutoTooBig,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      if (folders.available)
        _Card(
          title: t.backupFolderTitle,
          children: [
            Text(
              folder == null
                  ? t.backupFolderNone
                  : t.backupFolderChosen(_folderName ?? '…'),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('backup-folder'),
                onPressed: _backingUp ? null : _pickFolder,
                icon: besideWords(
                  context,
                  const Icon(Icons.folder_open_outlined),
                ),
                label: ActionWords(
                  Icons.folder_open_outlined,
                  Text(t.backupChooseFolder),
                ),
              ),
            ),
            if (folder != null || _store.autoBackupOn) ...[
              SwitchBelow(
                switchKey: const ValueKey('backup-weekly'),
                padding: const EdgeInsets.symmetric(vertical: 8),
                title: Text(t.backupWeekly),
                subtitle: Text(t.backupWeeklyDetail),
                value: _store.backupsWeekly,
                onChanged: _setWeekly,
              ),
              Text(_status(t, when)),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: _backingUp
                    ? _Busy(t.backupWorking)
                    : FilledButton(
                        key: const ValueKey('backup-now'),
                        onPressed: _backUp,
                        child: ActionWords(
                          Icons.backup_outlined,
                          Text(t.backupNow),
                        ),
                      ),
              ),
            ],
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final when = numericDate(Localizations.localeOf(context).toString())
        .add_Hm();
    return Scaffold(
      appBar: pageBar(context, title: t.backupsTitle),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 8, 16, 24),
        ),
        children: [
          Text(t.backupsIntro),
          const SizedBox(height: 16),
          if (_store.backupsSetUp) ..._setUpDone(t, when) else ..._setUpForm(t),
          if (!_store.backupsSetUp) ...[
            const SizedBox(height: 16),
            _legacyCard(t),
          ],
          if (BundleScope.of(context).available) ...[
            _Card(
              title: t.backupOpenTitle,
              children: [
                Text(t.backupOpenIntro),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('backup-open'),
                    onPressed: () => unawaited(
                      openBackupFile(context, _store, derive: widget.derive),
                    ),
                    icon: besideWords(
                      context,
                      const Icon(Icons.restore_page_outlined),
                    ),
                    label: ActionWords(
                      Icons.restore_page_outlined,
                      Text(t.backupOpen),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One part of the Backups page on an embossed card.
class _Card extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _Card({required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Embossed(
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

/// A small spinner with what it waits for.
class _Busy extends StatelessWidget {
  final String text;

  const _Busy(this.text);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      const SizedBox(width: 12),
      Flexible(child: Text(text)),
    ],
  );
}
