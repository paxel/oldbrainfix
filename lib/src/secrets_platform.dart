import 'package:flutter/services.dart';

/// The platform seam for a few short texts kept for this phone only
/// (obf-1192, ADR 0063), such as the API key of Ask's provider: the
/// Android Keystore (android/…/Secrets.kt) or the iPhone's Keychain
/// (ios/Runner/SecretsChannel.swift). Never in a Backup or a sync.
/// Widget tests hand in a fake.
abstract interface class SecretsPlatform {
  /// The text kept as [name]; null for none.
  Future<String?> read(String name);

  /// Keeps [value] as [name], or removes it for null; whether it was
  /// kept.
  Future<bool> write(String name, String? value);
}

/// Nothing kept: the default where none is handed in.
class NoSecrets implements SecretsPlatform {
  const NoSecrets();

  @override
  Future<String?> read(String name) async => null;

  @override
  Future<bool> write(String name, String? value) async => false;
}

/// The phone's own secure storage behind the app's method channel; no
/// library.
class DeviceSecrets implements SecretsPlatform {
  static const _channel = MethodChannel('io.github.paxel.oldbrainfix/secrets');

  const DeviceSecrets();

  @override
  Future<String?> read(String name) async {
    try {
      return await _channel.invokeMethod<String>('read', {'name': name});
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> write(String name, String? value) async {
    try {
      return await _channel.invokeMethod<bool>('write', {
            'name': name,
            'value': value,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
