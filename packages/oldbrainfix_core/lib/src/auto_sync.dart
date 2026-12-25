import 'lan_host.dart' show PairedHost;
import 'pairing.dart';
import 'store.dart';

/// Automatic sync (ADR 0003): paired Devices find each other on the same
/// network and sync on their own, so nobody has to remember to.

extension AutoSyncDevices on Store {
  static const _conflictsKey = 'sync:conflictsArrived';

  /// The paired Devices this one syncs with on its own: those that host
  /// (their certificate's whole fingerprint is pinned) with the switch
  /// on.
  List<PairedDevice> autoSyncDevices() => [
    for (final device in pairedDevices())
      if (device.fingerprint.length == 64 && autoSyncOn(device.id)) device,
  ];

  /// Whether some paired Device syncs with this one on its own, so the
  /// paired host ([PairedHost]) is wanted, as the desktop core's
  /// `auto_sync_wanted`.
  bool get autoSyncWanted => pairedDevices().any((d) => autoSyncOn(d.id));

  /// Whether a sync nobody watched, in the background, brought
  /// Conflicts that were not announced yet.
  bool get conflictsArrived => localSetting(_conflictsKey) != null;

  set conflictsArrived(bool arrived) => arrived
      ? setLocalSetting(_conflictsKey, '1')
      : removeLocalSetting(_conflictsKey);
}

/// When the open app syncs (ADR 0003, obf-1365): one round every
/// [every], counted from the round before, so what changed arrives
/// eventually, not at once. Nothing else starts one: not the app
/// showing, a Device showing up or a change made here. Pure; the time is
/// handed in.
class AutoSyncSchedule {
  static const every = Duration(minutes: 1);

  /// When the next round is due, once the app showed.
  DateTime? _next;

  /// The app shows: a round planned for later stays where it is; one
  /// that is past, or none at all, comes [every] from now, not at once.
  void shown(DateTime now) {
    final next = _next;
    if (next == null || !next.isAfter(now)) _next = now.add(every);
  }

  /// When the next round is due, for the timer; null before the app
  /// showed.
  DateTime? get next => _next;

  /// Whether a round is due by [now]; taking it plans the next one
  /// [every] later.
  bool take(DateTime now) {
    final next = _next;
    if (next == null || next.isAfter(now)) return false;
    _next = now.add(every);
    return true;
  }
}
