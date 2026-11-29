import 'dart:convert';

import 'backup_settings.dart';
import 'pairing.dart';
import 'store.dart';

/// What makes a folder Backup restore the Device completely (ADR 0016,
/// obf-1169): one record after the settings, `{"local":{"app":…,
/// "settings":{…}}}`, keys sorted, each value as the Device keeps it.
/// The App Lock with its PIN's hash, biometrics and relock time, the
/// Area Locks, the shared folder, the Backup folder with its weekly
/// switch, the paired host's port, and the paired Devices with their
/// switch for automatic sync and their address by hand. Only these keys
/// go into it and come out of it, each only with a value a Device could
/// have kept, so a crafted file plants no signing seed, no backup key
/// and no certificate. The desktop core keeps the same list,
/// `backup_local.rs`.

/// Which of the record's settings a restoring Device takes.
enum _Kind {
  /// The phone only: the App Lock and the Area Locks.
  lock,

  /// Only the app that wrote the record: a folder is a tree URI on the
  /// phone and a path on the desktop, the port the one that app hosts on.
  sameApp,
}

/// The app as a Backup's `local` record names it.
String _appName(SettingsApp app) => switch (app) {
  SettingsApp.phone => 'phone',
  SettingsApp.desktop => 'desktop',
};

bool _switch(String value) => value == 'true' || value == 'false';

/// Digits without a leading zero, `0` itself when [zero], at most [max].
bool Function(String) _number(int max, {bool zero = false}) => (value) {
  if (!RegExp(r'^[0-9]{1,7}$').hasMatch(value)) return false;
  if (value == '0') return zero;
  if (value.startsWith('0')) return false;
  return int.parse(value) <= max;
};

/// A PIN's hash as `PinHash` keeps it, with a sane number of rounds.
bool _pinHash(String value) {
  final match = RegExp(
    r'^pbkdf2-sha256\$([1-9][0-9]{0,6})\$([0-9a-f]{2,128})\$([0-9a-f]{2,128})$',
  ).firstMatch(value);
  if (match == null) return false;
  return int.parse(match.group(1)!) <= 1000000;
}

/// Area ids, joined by commas, as the Area Locks keep them.
bool _areaIds(String value) =>
    value.length <= 65536 && RegExp(r'^[A-Za-z0-9:_,-]*$').hasMatch(value);

/// A folder as the platform keeps it: a path or a URI, one line.
bool _folder(String value) =>
    value.isNotEmpty &&
    value.length <= 4096 &&
    !value.codeUnits.any((c) => c < 0x20 || c == 0x7f);

typedef _Local = ({String key, bool Function(String) offered, _Kind kind});

/// Every setting of the record but the paired Devices, by key.
final List<_Local> _local = [
  (key: 'appLock', offered: _switch, kind: _Kind.lock),
  (key: 'backup:folder', offered: _folder, kind: _Kind.sameApp),
  (key: 'backup:weekly', offered: (v) => v == 'off', kind: _Kind.sameApp),
  (key: 'folder', offered: _folder, kind: _Kind.sameApp),
  (key: 'lan:port', offered: _number(65535), kind: _Kind.sameApp),
  (key: 'lockBiometrics', offered: _switch, kind: _Kind.lock),
  (key: 'lockPin', offered: _pinHash, kind: _Kind.lock),
  (key: 'lockedAreas', offered: _areaIds, kind: _Kind.lock),
  (key: 'lockedAreasFull', offered: _areaIds, kind: _Kind.lock),
  (key: 'relockMinutes', offered: _number(1440, zero: true), kind: _Kind.lock),
];

const _paired = 'paired:';
const _auto = 'autosync:';
const _address = 'address:';

final _deviceId = RegExp(r'^[0-9a-f]{32}$');
final _fingerprint = RegExp(r'^([0-9a-f]{64})?$');

/// [device] as the record carries it: keys sorted, as the desktop core
/// writes it.
String _pairedText(PairedDevice device) {
  final json = device.toJson();
  final keys = json.keys.toList()..sort();
  return jsonEncode({for (final k in keys) k: json[k]});
}

/// The paired Device kept as [value] under the id [id], when it is one.
PairedDevice? _pairedIn(String id, String value) {
  if (!_deviceId.hasMatch(id)) return null;
  try {
    final device = PairedDevice.fromJson(jsonDecode(value));
    if (device == null ||
        device.id != id ||
        !_fingerprint.hasMatch(device.fingerprint)) {
      return null;
    }
    // A port no address has is none, as the desktop core reads it.
    final port = device.port;
    if (port == null || (port >= 0 && port <= 65535)) return device;
    return PairedDevice(
      id: device.id,
      name: device.name,
      fingerprint: device.fingerprint,
      host: device.host,
      port: null,
      lastSync: device.lastSync,
      shared: device.shared,
    );
  } on FormatException {
    return null;
  }
}

/// The `local` record of a Backup of [store], written by [app]; null when
/// it holds none of these settings.
Map<String, Object>? localRecord(Store store, SettingsApp app) {
  final settings = <String, String>{};
  for (final setting in _local) {
    final value = store.localSetting(setting.key);
    if (value != null && setting.offered(value)) settings[setting.key] = value;
  }
  for (final device in store.pairedDevices()) {
    final id = device.id;
    final value = _pairedText(device);
    if (_pairedIn(id, value) == null) continue;
    settings['$_paired$id'] = value;
    if (!store.autoSyncOn(id)) settings['$_auto$id'] = 'off';
    if (store.handAddress(id) case final hand?) {
      settings['$_address$id'] = hand.text;
    }
  }
  if (settings.isEmpty) return null;
  final keys = settings.keys.toList()..sort();
  return {
    'app': _appName(app),
    'settings': {for (final k in keys) k: settings[k]!},
  };
}

/// What [app] takes of a Backup's `local` [record], as the local settings
/// to keep, sorted by key: the paired Devices, each with its switch and
/// its address by hand; the locks on the phone, the PIN's hash only as
/// one and the App Lock only with it; and the folders and the port only
/// from a Backup of the same app. Anything else is passed over.
List<(String, String)> takenLocal(Object? record, SettingsApp app) {
  if (record is! Map) return const [];
  final settings = record['settings'];
  if (settings is! Map) return const [];
  final same = record['app'] == _appName(app);
  final taken = <(String, String)>[];
  String? text(String key) =>
      settings[key] is String ? settings[key] as String : null;
  for (final setting in _local) {
    final value = text(setting.key);
    if (value == null || !setting.offered(value)) continue;
    final takes = switch (setting.kind) {
      _Kind.lock => app == SettingsApp.phone,
      _Kind.sameApp => same,
    };
    if (takes) taken.add((setting.key, value));
  }
  if (!taken.any((t) => t.$1 == 'lockPin')) {
    taken.removeWhere((t) => t.$1 == 'appLock');
  }
  for (final key in settings.keys) {
    if (key is! String || !key.startsWith(_paired)) continue;
    final id = key.substring(_paired.length);
    final value = text(key);
    final device = value == null ? null : _pairedIn(id, value);
    if (device == null) continue;
    taken.add((key, _pairedText(device)));
    if (text('$_auto$id') == 'off') taken.add(('$_auto$id', 'off'));
    final typed = text('$_address$id');
    if (typed != null) {
      if (HandAddress.parse(typed) case final hand?) {
        taken.add(('$_address$id', hand.text));
      }
    }
  }
  return taken..sort((a, b) => a.$1.compareTo(b.$1));
}
