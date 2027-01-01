import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'app_lock.dart';
import 'backup_screen.dart';
import 'l10n.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'restore_screen.dart';
import 'system_bars.dart';

/// Opens "Forgot PIN?"; whether a new PIN was set there, which only the
/// owner can.
Future<bool> openForgotPin(BuildContext context, Store store) async =>
    await Navigator.of(context).push(
      MaterialPageRoute<bool>(builder: (_) => ForgotPinScreen(store: store)),
    ) ??
    false;

/// "Forgot PIN?", beside every field that asks for the PIN.
class ForgotPinButton extends StatelessWidget {
  final VoidCallback onPressed;

  const ForgotPinButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) => TextButton(
    key: const ValueKey('forgotPin'),
    onPressed: onPressed,
    child: ActionWords(Icons.help_outline, Text(context.t.forgotPin)),
  );
}

/// The way back after a forgotten PIN (obf-1427, ADR 0096): the
/// passphrase or the recovery key of the person's Backups, checked here
/// without a Backup file, then a new PIN. Without either it only says
/// what stays locked; it deletes nothing. Pops true once a new PIN is
/// set.
class ForgotPinScreen extends StatefulWidget {
  final Store store;

  /// How the passphrase's key is derived; in an isolate by default.
  final PassKeyDeriver derive;

  const ForgotPinScreen({
    super.key,
    required this.store,
    this.derive = isolatePassKey,
  });

  @override
  State<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends State<ForgotPinScreen> {
  var _busy = false;
  var _wrong = false;

  /// Tells the form to forget what was typed: once it was right, and
  /// when the app comes back after the re-lock time, as someone else may
  /// hold the phone then.
  final _forget = ValueNotifier(0);
  late final _away = LockScope.of(context)?.timesAway;

  @override
  void initState() {
    super.initState();
    _away?.addListener(_left);
  }

  void _left() => _forget.value++;

  @override
  void dispose() {
    _away?.removeListener(_left);
    _forget.dispose();
    super.dispose();
  }

  Future<void> _check(String? passphrase, String? code) async {
    setState(() {
      _busy = true;
      _wrong = false;
    });
    var right = false;
    final asked = _forget.value;
    try {
      right = await widget.store.opensOwnBackups(
        passphrase: passphrase,
        recoveryCode: code,
        derive: widget.derive,
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _wrong = !right;
        });
      }
    }
    if (!right || !mounted || _forget.value != asked) return;
    _forget.value++;
    final pin = await askNewPin(context, widget.store);
    if (pin == null || !mounted) return;
    widget.store.setPin(pin);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final setUp = widget.store.backupsSetUp;
    return Scaffold(
      appBar: pageBar(context, title: t.forgotPin),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 8, 16, 24),
        ),
        children: [
          Text(setUp ? t.forgotPinIntro : t.forgotPinNoBackups),
          const SizedBox(height: 16),
          if (setUp) ...[
            BackupUnlockForm(
              busy: _busy,
              action: t.forgotPinContinue,
              actionIcon: Icons.pin_outlined,
              working: t.forgotPinChecking,
              onUnlock: _check,
              emptyOn: _forget,
            ),
            if (_wrong)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    t.forgotPinWrong,
                    key: const ValueKey('forgotPinWrong'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            Text(t.forgotPinNeither, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
          ],
          Text(t.forgotPinStaysLocked),
        ],
      ),
    );
  }
}

/// Says that a forgotten PIN has no way back while no Backups are set
/// up, with the way to set them up; nothing once they are (obf-1427).
class NoWayBackNote extends StatefulWidget {
  final Store store;

  const NoWayBackNote({super.key, required this.store});

  @override
  State<NoWayBackNote> createState() => _NoWayBackNoteState();
}

class _NoWayBackNoteState extends State<NoWayBackNote> {
  Future<void> _setUp() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BackupScreen(store: widget.store),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    // A Legacy space makes no Backups (obf-1202).
    if (store.backupsSetUp || store.isLegacySpace) {
      return const SizedBox.shrink();
    }
    final t = context.t;
    return Column(
      key: const ValueKey('noWayBack'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.pinNoWayBack),
        TextButton(
          key: const ValueKey('noWayBackSetUp'),
          onPressed: _setUp,
          child: ActionWords(Icons.backup_outlined, Text(t.backupSetUp)),
        ),
      ],
    );
  }
}
