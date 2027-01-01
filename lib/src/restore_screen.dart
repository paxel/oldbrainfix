import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'backup_screen.dart';
import 'bundle_platform.dart';
import 'failure_dialog.dart';
import 'folder_platform.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'pairing_platform.dart';
import 'photo_platform.dart';
import 'pictograms.dart';
import 'secret_field.dart';
import 'system_bars.dart';
import 'tap_mark.dart';

/// The newest Backup in [dir] by when it was made, or null when none
/// lies there: what Android's Auto Backup brought back (ADR 0010).
String? newestBackupIn(String dir) {
  final List<File> files;
  try {
    files = Directory(dir).listSync().whereType<File>().toList();
  } on FileSystemException {
    return null;
  }
  String? newest;
  DateTime? made;
  for (final file in files) {
    if (!file.path.endsWith('.$backupExtension')) continue;
    final BackupHeader? header;
    try {
      header = readBackupHeader(file.path);
    } on FileSystemException {
      continue;
    } on BackupException {
      // Of a later format: this version cannot restore it.
      continue;
    }
    if (header == null) continue;
    if (made == null || header.created.isAfter(made)) {
      newest = file.path;
      made = header.created;
    }
  }
  return newest;
}

/// First start, before the Starter Set (ADR 0016): a Backup file picked
/// and opened with the passphrase, or with the recovery key typed or
/// scanned from the Recovery Sheet, goes into the empty log. Pops with
/// what was restored, announced at the top with what to set again behind
/// the tap; that nothing was is announced too, why behind the tap.
///
/// With [found], the Backup Android's Auto Backup brought back from the
/// user's Google account (ADR 0010) is open at once, asking for the
/// passphrase or the recovery key; it is never removed here, and
/// "Start without it" pops with nothing. That one restores as before;
/// a Backup file picked restores the Device completely, its locks,
/// folders and paired Devices too (obf-1169), and when folders came
/// back, one step asks for them again through [folders]' picker, at each
/// folder as it was: the platform does not bring its grants back. A
/// folder not chosen again is forgotten.
class RestoreScreen extends StatefulWidget {
  final Store store;

  /// The Backup that came back with the app, if one did.
  final String? found;

  /// The folder picker the folders that came back are chosen again in.
  final FolderPlatform folders;

  /// How the passphrase's key is derived; in an isolate by default.
  final PassKeyDeriver derive;

  const RestoreScreen({
    super.key,
    required this.store,
    this.found,
    this.folders = const NoFolders(),
    this.derive = isolatePassKey,
  });

  @override
  State<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends State<RestoreScreen> {
  String? _path;
  BackupHeader? _header;
  var _busy = false;

  /// What was restored, while the folders are asked for again.
  RestoreResult? _folders;

  @override
  void initState() {
    super.initState();
    if (widget.found case final found?) {
      try {
        _header = readBackupHeader(found);
      } on BackupException {
        // Of a later format: picked by hand, it says so.
      }
      if (_header != null) _path = found;
    }
  }

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  /// Announces that the Backup was not restored; the tap opens [cause],
  /// [fix] and [details].
  void _notRestored(String cause, String fix, String details) {
    final t = context.t;
    announceFailure(
      context,
      t.restoreNotDone,
      title: t.restoreNotDoneTitle,
      cause: cause,
      fix: fix,
      details: details,
    );
  }

  /// Removes the copy of the file picked; the Backup that came back with
  /// the app stays.
  void _drop() {
    final path = _path;
    if (path == null || path == widget.found) return;
    try {
      File(path).deleteSync();
    } on FileSystemException {
      // Gone already.
    }
  }

  Future<void> _pick() async {
    final t = context.t;
    final path = await BundleScope.of(context).pick();
    if (!mounted || path == null) return;
    _drop();
    BackupHeader? header;
    var later = false;
    try {
      header = readBackupHeader(path);
    } on BackupException {
      later = true;
    }
    setState(() {
      _path = header == null ? null : path;
      _header = header;
    });
    if (header == null) {
      try {
        File(path).deleteSync();
      } on FileSystemException {
        // Gone already.
      }
      if (later) {
        _notRestored(
          t.restoreNeedsUpdate,
          t.updateOpenAgainFix,
          'backup: a Backup of a later format',
        );
      } else {
        _notRestored(
          t.restoreNotABackup,
          t.restorePickFix,
          'backup: no Backup header in the file picked',
        );
      }
    }
  }

  Future<void> _restore(String? passphrase, String? code) async {
    final t = context.t;
    final header = _header;
    final path = _path;
    if (header == null || path == null) return;
    // Its end marks the tap that began it once more (obf-1204).
    final tap = TapMarks.work(context);
    setState(() => _busy = true);
    // Why nothing was restored, what to do, and the full text.
    (String, String, String)? failure;
    RestoreResult? result;
    try {
      final key = await unlockBackup(
        header,
        passphrase: passphrase,
        recoveryCode: code,
        derive: widget.derive,
      );
      if (key == null) {
        failure = (
          t.restoreWrong,
          t.restoreWrongFix,
          'backup: the passphrase or recovery key does not open it',
        );
      } else {
        // Google's copy restores as before (obf-1169).
        result = await restoreBackup(
          widget.store,
          path,
          key,
          complete: path != widget.found,
        );
      }
    } on BackupException catch (e) {
      final (cause, fix) = backupRefusal(
        t,
        e.problem,
        damagedFix: t.restoreDamagedFix,
      );
      failure = (cause, fix, '$e');
    } on Object catch (e) {
      failure = (t.restoreFailedCause, t.restoreFailedFix, '$e');
    }
    tap.done(failed: failure != null || result == null);
    if (!mounted) return;
    setState(() => _busy = false);
    if (failure != null || result == null) {
      final (cause, fix, details) =
          failure ??
          (t.restoreFailedCause, t.restoreFailedFix, 'backup: no result');
      _notRestored(cause, fix, details);
      return;
    }
    if (widget.folders.available &&
        (result.syncFolder != null || result.backupFolder != null)) {
      setState(() => _folders = result);
      return;
    }
    _done(result);
  }

  /// Says what came back, the folders as they are now, and pops with
  /// what was restored.
  void _done(RestoreResult result) {
    final t = context.t;
    final store = widget.store;
    final folders = store.syncFolder != null || store.backupFolder != null;
    announceDone(
      context,
      t.restoreDoneShort,
      result.complete
          ? [
              t.restoreDoneComplete(result.entries),
              if (result.locks) t.restoreDoneLocks,
              if (folders) t.restoreDoneFolders,
              if (result.paired > 0) t.restoreDonePaired(result.paired),
            ].join(' ')
          : t.restoreDone(result.entries),
    );
    Navigator.of(context).pop(result);
  }

  /// Opens the picker at the shared folder that came back, then at the
  /// Backup folder when it is another; each one chosen is kept, each one
  /// backed out of forgotten.
  Future<void> _chooseFolders(RestoreResult result) async {
    final store = widget.store;
    final shared = result.syncFolder;
    final backups = result.backupFolder;
    setState(() => _busy = true);
    String? picked;
    if (shared != null) {
      picked = await widget.folders.pick(start: shared);
      if (picked != null) {
        store.chooseSyncFolder(picked);
      } else {
        store.forgetSyncFolder();
      }
    }
    if (backups != null) {
      store.backupFolder = backups == shared
          ? picked
          : await widget.folders.pick(start: backups);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _done(result);
  }

  /// Leaves the folders for later: forgotten, they are chosen anew on
  /// their pages.
  void _foldersLater(RestoreResult result) {
    widget.store
      ..forgetSyncFolder()
      ..backupFolder = null;
    _done(result);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (_folders case final result?) return _folderStep(context, result);
    final header = _header;
    final found = _path != null && _path == widget.found;
    final pick = FilledButton.icon(
      key: const ValueKey('restore-pick'),
      onPressed: _busy ? null : _pick,
      icon: besideWords(context, const Icon(Icons.folder_open_outlined)),
      label: ActionWords(Icons.folder_open_outlined, Text(t.restorePick)),
    );
    return Scaffold(
      appBar: pageBar(
        context,
        title: found ? t.restoreFoundTitle : t.restoreOffer,
      ),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 8, 16, 24),
        ),
        children: [
          Text(found ? t.restoreFound : t.restoreIntro),
          const SizedBox(height: 16),
          if (!found) ...[
            Align(alignment: Alignment.centerLeft, child: pick),
            const SizedBox(height: 16),
          ],
          if (header != null)
            BackupUnlockForm(
              header: header,
              busy: _busy,
              action: t.restoreStart,
              working: t.restoreWorking,
              onUnlock: _restore,
            ),
          if (found) ...[
            const SizedBox(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: const ValueKey('restore-skip'),
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: ActionWords(Icons.close, Text(t.restoreFoundSkip)),
                ),
                if (BundleScope.of(context).available) pick,
              ],
            ),
          ],
        ],
      ),
    );
  }
}

extension on _RestoreScreenState {
  /// The step after a restore that brought folders back: they are chosen
  /// again, the picker at each one, or later.
  Widget _folderStep(BuildContext context, RestoreResult result) {
    final t = context.t;
    // Back is Later: the restore is done either way.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) _foldersLater(result);
      },
      child: Scaffold(
        appBar: pageBar(
          context,
          title: t.restoreFoldersTitle,
          onBack: _busy ? null : () => _foldersLater(result),
        ),
        body: ListView(
          padding: clearOfSystemBars(
            context,
            const EdgeInsets.fromLTRB(16, 8, 16, 24),
          ),
          children: [
            Text(t.restoreFoldersText),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('restore-folders-choose'),
                  onPressed: _busy ? null : () => _chooseFolders(result),
                  icon: besideWords(
                    context,
                    const Icon(Icons.folder_open_outlined),
                  ),
                  label: ActionWords(
                    Icons.folder_open_outlined,
                    Text(t.restoreFoldersChoose),
                  ),
                ),
                OutlinedButton(
                  key: const ValueKey('restore-folders-later'),
                  onPressed: _busy ? null : () => _foldersLater(result),
                  child: ActionWords(Icons.snooze, Text(t.restoreFoldersLater)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Why a Backup was refused for [problem], and what to do: as restoring
/// and opening one to take Notes back say it (#285), a damaged one with
/// [damagedFix].
(String, String) backupRefusal(
  AppLocalizations t,
  BackupProblem problem, {
  required String damagedFix,
}) => switch (problem) {
  BackupProblem.notABackup => (t.restoreNotABackup, t.restorePickFix),
  BackupProblem.needsUpdate => (t.restoreNeedsUpdate, t.updateOpenAgainFix),
  BackupProblem.wrongSecret => (t.restoreWrong, t.restoreWrongFix),
  BackupProblem.damaged => (t.restoreDamagedCause, damagedFix),
  BackupProblem.notEmpty => (t.restoreNotEmpty, t.restoreNotEmptyFix),
};

/// The Backup [header] says when it was made, then the passphrase, the
/// recovery key typed or scanned from the Recovery Sheet, and [action];
/// [working] beside a spinner while [busy]. Hands [onUnlock] the
/// passphrase, or the recovery key once it reads as one: restoring a
/// Backup and opening one to take Notes back ask alike (#285).
class BackupUnlockForm extends StatefulWidget {
  /// Of the Backup to open; null when no file is opened (obf-1427).
  final BackupHeader? header;
  final bool busy;
  final String action;
  final IconData actionIcon;
  final String working;
  final void Function(String? passphrase, String? recoveryCode) onUnlock;

  /// Empties the fields each time it tells; null never does.
  final Listenable? emptyOn;

  const BackupUnlockForm({
    super.key,
    this.header,
    required this.busy,
    required this.action,
    this.actionIcon = Icons.restore_page_outlined,
    required this.working,
    required this.onUnlock,
    this.emptyOn,
  });

  @override
  State<BackupUnlockForm> createState() => _BackupUnlockFormState();
}

class _BackupUnlockFormState extends State<BackupUnlockForm> {
  final _passphrase = TextEditingController();
  final _code = TextEditingController();

  /// Whether the key typed is no recovery key; said under the field
  /// until it changes.
  var _codeInvalid = false;

  /// Whether the camera is open for the Recovery Sheet: the key it reads
  /// stays, however long that took.
  var _scanning = false;

  @override
  void initState() {
    super.initState();
    widget.emptyOn?.addListener(_empty);
  }

  void _empty() {
    _passphrase.clear();
    if (!_scanning) _code.clear();
  }

  @override
  void dispose() {
    widget.emptyOn?.removeListener(_empty);
    _passphrase.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Takes a photo of the Recovery Sheet and reads the key in its QR.
  Future<void> _scan() async {
    final t = context.t;
    final photos = PhotoScope.of(context);
    final pairing = PairingScope.of(context);
    String? code;
    _scanning = true;
    try {
      final photo = await photos.takePhoto();
      if (!mounted || photo == null) return;
      code = await pairing.readQr(photo);
    } finally {
      _scanning = false;
    }
    if (!mounted) return;
    if (code == null || decodeRecoveryCode(code) == null) {
      announceFailure(
        context,
        t.codeNotRead,
        title: t.codeNotReadTitle,
        cause: t.restoreNoCode,
        fix: t.restoreNoCodeFix,
        details: 'recovery key: none in the photo',
      );
      return;
    }
    setState(() {
      _codeInvalid = false;
      _code.text = code ?? '';
    });
  }

  void _unlock() {
    if (widget.busy) return;
    final code = _code.text.trim();
    if (code.isNotEmpty && decodeRecoveryCode(code) == null) {
      setState(() => _codeInvalid = true);
      return;
    }
    if (_codeInvalid) setState(() => _codeInvalid = false);
    widget.onUnlock(
      code.isEmpty ? _passphrase.text : null,
      code.isEmpty ? null : code,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final busy = widget.busy;
    final when = DateFormat.yMMMMd(Localizations.localeOf(context).toString())
        .add_Hm();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.header case final header?) ...[
          Text(
            t.restoreFile(when.format(header.created.toLocal())),
            style: sectionHeading(context),
          ),
          const SizedBox(height: 16),
        ],
        SecretField(
          name: 'restore-passphrase',
          controller: _passphrase,
          enabled: !busy,
          decoration: InputDecoration(
            labelText: t.backupPassphrase,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (_) => _unlock(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Center(child: Text(t.restoreOr)),
        ),
        if (PhotoScope.of(context).available) ...[
          OutlinedButton.icon(
            key: const ValueKey('restore-scan'),
            onPressed: busy ? null : _scan,
            icon: besideWords(context, const Icon(Icons.qr_code_scanner)),
            label: ActionWords(Icons.qr_code_scanner, Text(t.restoreScan)),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          key: const ValueKey('restore-code'),
          controller: _code,
          enabled: !busy,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            labelText: t.restoreCodeLabel,
            border: const OutlineInputBorder(),
            errorText: _codeInvalid ? t.restoreInvalidCode : null,
          ),
          onChanged: (_) {
            if (_codeInvalid) setState(() => _codeInvalid = false);
          },
          onSubmitted: (_) => _unlock(),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: busy
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Flexible(child: Text(widget.working)),
                  ],
                )
              : FilledButton(
                  key: const ValueKey('restore'),
                  onPressed: _unlock,
                  child: ActionWords(widget.actionIcon, Text(widget.action)),
                ),
        ),
      ],
    );
  }
}
