import 'dart:convert';
import 'dart:typed_data';

import 'area_keys.dart';
import 'profiles.dart';
import 'signing.dart';
import 'store.dart';

/// The AXT key (ADR 0084): one random Ed25519 seed of the own Profile,
/// with which every AXT file of the user's Devices is signed, so another
/// app meets them as one sender. It travels where the backup key goes
/// (ADR 0016, 0017) and never to another person's Device.
extension AxtKey on Store {
  /// The local setting that keeps it: `{"key":…,"profile":…}`, keys
  /// sorted, the seed in base64 and the id of the Profile it was made
  /// for.
  static const setting = 'axt:key';

  /// The seed's bytes.
  static const seedBytes = 32;

  /// The AXT key that counts here, or null: one made for the own Profile.
  /// A Device that took another Profile over holds one that no longer
  /// counts.
  Uint8List? get axtKey => switch (_axtKeyHeld) {
    (final key, final profile) when profile == ownProfile?.id => key,
    _ => null,
  };

  /// The AXT key held, with the Profile it was made for; null for none or
  /// one that is not whole.
  (Uint8List, String)? get _axtKeyHeld {
    final raw = localSetting(setting);
    if (raw == null) return null;
    try {
      return switch (jsonDecode(raw)) {
        {'key': final String key, 'profile': final String profile} =>
          switch (_seedOf(key)) {
            final seed? => (seed, profile),
            null => null,
          },
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  /// The public key of the AXT key that counts here, or null.
  Uint8List? get axtPublicKey => switch (axtKey) {
    final seed? => SigningKey.fromSeed(seed).publicKey,
    null => null,
  };

  /// The AXT key as it travels to the user's other Devices: the seed and
  /// the own Profile it belongs to, keys sorted; null while none counts.
  Map<String, Object?>? get axtKeyToSend {
    final key = axtKey;
    final profile = ownProfile;
    if (key == null || profile == null) return null;
    return {'key': base64.encode(key), 'profile': profile.id};
  }

  /// Takes the AXT key [sent] by another of the user's own Devices, after
  /// its Profile was taken in: only one made for the own Profile, and only
  /// where none counts here or the sent one's base64 sorts after the one
  /// held, so Devices that made one apart end with the same. Returns
  /// whether it was kept.
  bool takeAxtKey(Object? sent) {
    if (sent case {'key': final String key, 'profile': final String profile}
        when profile == ownProfile?.id && _seedOf(key) != null) {
      final held = axtKey;
      if (held != null && key.compareTo(base64.encode(held)) <= 0) {
        return false;
      }
      _keepAxtKey(key, profile);
      return true;
    }
    return false;
  }

  /// The AXT key that counts here, made for the own Profile when there is
  /// none; null without an own Profile.
  Uint8List? makeAxtKey() {
    final held = axtKey;
    if (held != null) return held;
    // A Legacy space writes nothing in the person's name (ADR 0084).
    if (isLegacySpace) return null;
    final profile = ownProfile;
    if (profile == null) return null;
    final seed = secretBytes(seedBytes);
    _keepAxtKey(base64.encode(seed), profile.id);
    return seed;
  }

  void _keepAxtKey(String key, String profile) =>
      setLocalSetting(setting, jsonEncode({'key': key, 'profile': profile}));
}

/// The seed [key] holds in base64, written as base64 writes it; null for
/// anything else, as the desktop core reads it.
Uint8List? _seedOf(String key) {
  try {
    final seed = base64.decode(key);
    return seed.length == AxtKey.seedBytes && base64.encode(seed) == key
        ? seed
        : null;
  } on FormatException {
    return null;
  }
}
