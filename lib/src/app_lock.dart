import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'forgot_pin_screen.dart';
import 'l10n.dart';
import 'lock_platform.dart';
import 'pictograms.dart';
import 'schedule_text.dart';
import 'secret_field.dart';

/// The names of the routes that show while the app is locked: Capture
/// never needs unlocking, and neither does the full-screen alarm.
abstract final class LockFreeRoutes {
  static const capture = '/capture';
  static const ring = '/ring';

  static bool contains(Route<dynamic> route) =>
      route.settings.name == capture || route.settings.name == ring;
}

/// The App Lock and the Area Locks while the app runs (CONTEXT.md,
/// "Privacy"). The app starts locked when the App Lock is on, and locks
/// again once it was in the background for the Device's re-lock time;
/// an Area opened with the PIN or biometrics stays open until then, or
/// until the user is back on the Agenda or the Dashboard; those the
/// Dashboard kept open close in the background too (obf-1295). Which
/// Areas are locked, the
/// PIN and the rest are this Device's settings (ADR 0008).
class AppLock extends ChangeNotifier {
  final Store store;
  final LockPlatform platform;

  late bool _locked = store.appLockOn;
  final _open = <String>{};
  DateTime? _hiddenAt;

  /// Counts up each time the app comes back after the re-lock time,
  /// locked already or not: what was typed or proven before no longer
  /// counts (obf-1427).
  final timesAway = ValueNotifier(0);
  var _asking = 0;

  /// Whether the run it locked is over: the app going away and coming
  /// back reads nothing then (obf-1059).
  var _disposed = false;

  AppLock({required this.store, this.platform = const NoBiometrics()});

  /// Whether the App Lock stands in front of browsing now.
  bool get locked => _locked && store.appLockOn;

  /// Whether the locked Area [areaId] is closed now.
  bool isAreaClosed(String areaId) =>
      store.isAreaLocked(areaId) && !_open.contains(areaId);

  /// The locked Areas that are closed now, whose Notes stay out of every
  /// list, the tag tree's included.
  Set<String> get closedAreas => {
    for (final area in Places(store).areas())
      if (isAreaClosed(area.id)) area.id,
  };

  /// Whether [note] stays out of every list now.
  bool hides(Note note) => AreaLocks(store).hides(note, _open);

  /// Whether [routine] stays out of every list now, as its Note does.
  bool hidesRoutine(Routine routine) =>
      AreaLocks(store).hidesRoutine(routine, _open);

  /// Whether biometrics or the screen lock may unlock.
  bool get biometricsOn => store.biometricsOn;

  /// The PIN or biometrics were given at the App Lock.
  void unlock() {
    if (!_locked) return;
    _locked = false;
    notifyListeners();
  }

  /// Opens the locked Area [areaId] until the app locks again.
  void openArea(String areaId) {
    if (_open.add(areaId)) notifyListeners();
  }

  /// Closes every Area opened, as when the user is back on the Agenda;
  /// with [where], only the open Areas it says yes to.
  void closeAreas({bool Function(String areaId)? where}) {
    final before = _open.length;
    if (where == null) {
      _open.clear();
    } else {
      _open.removeWhere(where);
    }
    if (_open.length != before) notifyListeners();
  }

  /// Whether the system asks for biometrics or the screen lock now, which
  /// sends the app to the background without the user leaving it.
  bool get asking => _asking > 0;

  /// The app went to the background. While the system asks for
  /// biometrics or the screen lock, it does not count.
  void hidden() {
    if (_disposed || _asking > 0) return;
    _hiddenAt ??= store.clock();
  }

  /// The app is back: it locks again, and its Areas close, once it was
  /// away for the re-lock time.
  void shown() {
    if (_disposed) return;
    final at = _hiddenAt;
    _hiddenAt = null;
    if (at == null || store.clock().difference(at) < store.relockAfter) {
      return;
    }
    timesAway.value++;
    final lock = store.appLockOn && !_locked;
    if (!lock && _open.isEmpty) return;
    _locked = _locked || lock;
    _open.clear();
    notifyListeners();
  }

  /// Asks the system for biometrics or the screen lock, when they are
  /// switched on or [anyway]; whether the user gave them.
  Future<bool> biometrics(String title, {bool anyway = false}) async {
    if (!store.biometricsOn && !anyway) return false;
    _asking++;
    try {
      return await platform.authenticate(title: title);
    } finally {
      _asking--;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    timesAway.dispose();
    super.dispose();
  }
}

/// Hands the app's [AppLock] down to every screen.
class LockScope extends InheritedWidget {
  final AppLock lock;

  const LockScope({super.key, required this.lock, required super.child});

  /// The app's [AppLock], or null where there is none; read once, so it
  /// does not listen.
  static AppLock? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LockScope>()?.lock;

  @override
  bool updateShouldNotify(LockScope oldWidget) => lock != oldWidget.lock;
}

/// The text a Masked Occurrence of [routine] shows instead of its Note's:
/// "Private Reminder", or "Private Routine, 08:00" with the time of
/// [occurrence] when there is one.
String maskedText(
  AppLocalizations t,
  String locale,
  Routine routine, [
  Occurrence? occurrence,
]) {
  if (routine.isReminder) return t.maskedReminder;
  if (occurrence == null) return t.maskedRoutine;
  return t.maskedRoutineAt(occurrenceTime(t, locale, occurrence));
}

/// Makes sure it is the owner: biometrics or the screen lock when they
/// are on, else, or when they fail, the PIN. [title] says what for.
/// Whether they are; true at once while no PIN is set. [onNewPin] is
/// called when they forgot the PIN and set a new one on the way.
Future<bool> confirmOwner(
  BuildContext context,
  AppLock lock, {
  required String title,
  VoidCallback? onNewPin,
}) async {
  if (!lock.store.hasPin) return true;
  if (await lock.biometrics(title)) return true;
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) =>
        _PinDialog(store: lock.store, title: title, onNewPin: onNewPin),
  );
  return ok ?? false;
}

/// Opens the locked Area [areaId] after [confirmOwner]; true at once when
/// it is not closed or there is no lock.
Future<bool> openLockedArea(
  BuildContext context,
  AppLock? lock,
  String areaId,
  String areaName,
) async {
  if (lock == null || !lock.isAreaClosed(areaId)) return true;
  final ok = await confirmOwner(
    context,
    lock,
    title: context.t.unlockArea(areaName),
  );
  if (ok) lock.openArea(areaId);
  return ok;
}

/// Asks for the PIN; pops true once it is right, false when given up.
class _PinDialog extends StatefulWidget {
  final Store store;
  final String title;
  final VoidCallback? onNewPin;

  const _PinDialog({required this.store, required this.title, this.onNewPin});

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _pin = TextEditingController();
  var _wrong = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _check() {
    if (widget.store.checkPin(_pin.text)) {
      Navigator.of(context).pop(true);
      return;
    }
    _pin.clear();
    setState(() => _wrong = true);
  }

  Future<void> _forgot() async {
    final set = await openForgotPin(context, widget.store);
    if (!set) return;
    widget.onNewPin?.call();
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      icon: const Icon(Icons.lock_outline),
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PinField(
            key: const ValueKey('pinField'),
            controller: _pin,
            label: t.pinLabel,
            error: _wrong ? t.pinWrong : null,
            onSubmitted: _check,
          ),
          const SizedBox(height: 8),
          ForgotPinButton(onPressed: _forgot),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        TextButton(
          onPressed: _check,
          child: ActionWords(Icons.lock_open_outlined, Text(t.unlock)),
        ),
      ],
    );
  }
}

/// A field for a PIN: digits only, hidden until its eye shows them
/// (obf-1398), with the number keyboard. It is emptied when the app
/// comes back after the re-lock time, so nobody finds a PIN typed there
/// (obf-1427).
class PinField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? error;
  final VoidCallback? onSubmitted;
  final bool autofocus;

  const PinField({
    super.key,
    required this.controller,
    required this.label,
    this.error,
    this.onSubmitted,
    this.autofocus = true,
  });

  @override
  State<PinField> createState() => _PinFieldState();
}

class _PinFieldState extends State<PinField> {
  late final _away = LockScope.of(context)?.timesAway;

  @override
  void initState() {
    super.initState();
    _away?.addListener(_empty);
  }

  @override
  void dispose() {
    _away?.removeListener(_empty);
    super.dispose();
  }

  void _empty() => widget.controller.clear();

  @override
  Widget build(BuildContext context) => SecretField(
    controller: widget.controller,
    autofocus: widget.autofocus,
    keyboardType: TextInputType.number,
    maxLength: PinHash.maxLength,
    textInputAction: TextInputAction.done,
    onSubmitted: (_) => widget.onSubmitted?.call(),
    decoration: InputDecoration(
      labelText: widget.label,
      errorText: widget.error,
      counterText: '',
    ),
  );
}

/// Asks for a new PIN twice, and says when [store] has no way back after
/// a forgotten one; the PIN, or null when given up, which coming back
/// after the re-lock time counts as while a PIN is set: the owner who
/// was let in here may have put the phone down (obf-1427).
Future<String?> askNewPin(BuildContext context, Store store) async {
  final away = LockScope.of(context)?.timesAway;
  final since = away?.value;
  final pin = await showDialog<String>(
    context: context,
    builder: (_) => GoneWhenAway(
      store: store,
      since: since,
      child: _NewPinDialog(store: store),
    ),
  );
  return store.hasPin && away?.value != since ? null : pin;
}

/// Takes the page or dialog it stands on away when the app comes back
/// after the re-lock time while a PIN is set: the owner who was let in
/// there may have put the phone down (obf-1427). Only its own route
/// goes, so Capture and an alarm over it stay.
class GoneWhenAway extends StatefulWidget {
  final Store store;

  /// [AppLock.timesAway] when the route was asked for: one opened while
  /// the app was in the background is built only after it came back.
  final int? since;
  final Widget child;

  const GoneWhenAway({
    super.key,
    required this.store,
    this.since,
    required this.child,
  });

  @override
  State<GoneWhenAway> createState() => _GoneWhenAwayState();
}

class _GoneWhenAwayState extends State<GoneWhenAway> {
  late final _away = LockScope.of(context)?.timesAway;

  @override
  void initState() {
    super.initState();
    final away = _away;
    if (away == null) return;
    away.addListener(_go);
    final since = widget.since;
    if (since != null && since != away.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _go());
    }
  }

  void _go() {
    if (!mounted || !widget.store.hasPin) return;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  void dispose() {
    _away?.removeListener(_go);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _NewPinDialog extends StatefulWidget {
  final Store store;

  const _NewPinDialog({required this.store});

  @override
  State<_NewPinDialog> createState() => _NewPinDialogState();
}

class _NewPinDialogState extends State<_NewPinDialog> {
  final _pin = TextEditingController();
  final _again = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _again.dispose();
    super.dispose();
  }

  void _done() {
    final t = context.t;
    if (!PinHash.valid(_pin.text)) {
      setState(() => _error = t.pinTooShort(PinHash.minLength));
      return;
    }
    if (_pin.text != _again.text) {
      setState(() => _error = t.pinMismatch);
      return;
    }
    Navigator.of(context).pop(_pin.text);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      icon: const Icon(Icons.pin_outlined),
      title: Text(t.pinNewTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.pinNewExplain),
          PinField(
            key: const ValueKey('newPin'),
            controller: _pin,
            label: t.pinLabel,
          ),
          PinField(
            key: const ValueKey('newPinAgain'),
            controller: _again,
            label: t.pinAgainLabel,
            error: _error,
            autofocus: false,
            onSubmitted: _done,
          ),
          const SizedBox(height: 12),
          NoWayBackNote(store: widget.store),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        TextButton(
          onPressed: _done,
          child: ActionWords(Icons.save_outlined, Text(t.save)),
        ),
      ],
    );
  }
}

/// Covers [child], the editor, Area or Topic page of a Note or place in
/// the Area [areaId], while that Area is closed (obf-1275): its name,
/// "Locked" and "Unlock …", which asks for the fingerprint or PIN.
/// [child] stays alive under the cover, so the editor keeps its text and
/// the page its place; once unlocked it shows again as it was, and
/// [onUnlocked] reads it anew. No Area, or no lock, covers nothing.
class AreaLockCover extends StatelessWidget {
  final String? areaId;
  final String areaName;
  final VoidCallback? onUnlocked;
  final Widget child;

  const AreaLockCover({
    super.key,
    required this.areaId,
    required this.areaName,
    this.onUnlocked,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final lock = LockScope.of(context);
    final id = areaId;
    if (lock == null || id == null) return child;
    return ListenableBuilder(
      listenable: lock,
      builder: (context, _) {
        final closed = lock.isAreaClosed(id);
        return Stack(
          children: [
            // Hidden from the screen reader and the finger while covered.
            ExcludeSemantics(
              excluding: closed,
              child: IgnorePointer(ignoring: closed, child: child),
            ),
            if (closed)
              Positioned.fill(
                child: _LockCover(
                  areaName: areaName,
                  onUnlock: () async {
                    if (await openLockedArea(context, lock, id, areaName)) {
                      onUnlocked?.call();
                    }
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

/// What [AreaLockCover] shows: the Area's name, "Locked" and Unlock.
class _LockCover extends StatelessWidget {
  final String areaName;
  final VoidCallback onUnlock;

  const _LockCover({required this.areaName, required this.onUnlock});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final text = Theme.of(context).textTheme;
    return Material(
      key: const ValueKey('area-lock-cover'),
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 48),
                const SizedBox(height: 16),
                Text(
                  areaName,
                  style: text.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(t.areaLocked, style: text.bodyMedium),
                const SizedBox(height: 24),
                FilledButton.icon(
                  key: const ValueKey('area-lock-unlock'),
                  onPressed: onUnlock,
                  icon: besideWords(
                    context,
                    const Icon(Icons.lock_open_outlined),
                  ),
                  label: ActionWords(
                    Icons.lock_open_outlined,
                    Text(t.unlockArea(areaName)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
