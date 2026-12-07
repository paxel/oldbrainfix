import 'dart:typed_data';

import 'package:axt_protocol/axt_protocol.dart';

import 'store.dart';

/// The AXT library's state on this Device (ADR 0084): the rows of the
/// table `axt_state` beside the log, read into memory when the library
/// is opened, and what it changed written back in one transaction with
/// whatever the app writes in the same step ([commit]). Never synced,
/// not in a Backup and not in a Legacy copy.
final class AxtState implements AxtStore {
  final Map<String, Uint8List> _loaded;
  final Map<String, Uint8List> _values;

  AxtState._(this._loaded) : _values = Map.of(_loaded);

  /// The state as [store] keeps it now.
  factory AxtState.load(Store store) => AxtState._({
    for (final row in store.database.select('SELECT key, value FROM axt_state'))
      row['key'] as String: Uint8List.fromList(row['value'] as List<int>),
  });

  /// Writes what the library changed into [store], with [also], the
  /// app's writes of the same step, in one transaction: all of it or
  /// nothing.
  void commit(Store store, {void Function()? also}) {
    store.batch(() {
      final db = store.database;
      for (final MapEntry(:key, :value) in _values.entries) {
        if (_same(_loaded[key], value)) continue;
        db.execute(
          'INSERT OR REPLACE INTO axt_state (key, value) VALUES (?, ?)',
          [key, value],
        );
      }
      for (final key in _loaded.keys) {
        if (_values.containsKey(key)) continue;
        db.execute('DELETE FROM axt_state WHERE key = ?', [key]);
      }
      also?.call();
    });
    _loaded
      ..clear()
      ..addAll(_values);
  }

  @override
  Future<Uint8List?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, Uint8List value) async {
    _values[key] = Uint8List.fromList(value);
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }

  @override
  Future<List<String>> list(String prefix) async => [
    for (final key in _values.keys)
      if (key.startsWith(prefix)) key,
  ];

  @override
  Future<T> transaction<T>(Future<T> Function() body) async {
    final before = Map.of(_values);
    try {
      return await body();
    } catch (_) {
      _values
        ..clear()
        ..addAll(before);
      rethrow;
    }
  }
}

bool _same(Uint8List? a, Uint8List b) {
  if (a == null || a.length != b.length) return false;
  for (var i = 0; i < b.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
