import Flutter
import Foundation
import Security

/// The `secrets` channel on the iPhone (obf-1192, ADR 0063), answering
/// lib/src/secrets_platform.dart as Secrets.kt does: a few short texts,
/// such as the API key of Ask's provider, kept in the Keychain, for this
/// iPhone only. They are in no iCloud Keychain, no backup restored to
/// another iPhone and no Backup of the app's own.
enum SecretsChannel {
  static let name = "io.github.paxel.oldbrainfix/secrets"

  private static let service = "io.github.paxel.oldbrainfix.secrets"

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      guard let secret = args["name"] as? String, !secret.isEmpty else {
        result(nil)
        return
      }
      switch call.method {
      case "read":
        result(read(secret))
      case "write":
        // Whether it was kept, as Secrets.kt answers.
        result(write(secret, args["value"] as? String) == errSecSuccess)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func query(_ secret: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: secret,
    ]
  }

  /// The text kept as [secret]; nil for none, or one that cannot be read.
  static func read(_ secret: String) -> String? {
    var search = query(secret)
    search[kSecReturnData as String] = true
    search[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess,
      let data = item as? Data
    else { return nil }
    return String(data: data, encoding: .utf8)
  }

  /// Keeps [value] as [secret], or removes it for nil; the Keychain's
  /// status.
  static func write(_ secret: String, _ value: String?) -> OSStatus {
    let removed = SecItemDelete(query(secret) as CFDictionary)
    guard let value else {
      return removed == errSecItemNotFound ? errSecSuccess : removed
    }
    var item = query(secret)
    item[kSecValueData as String] = Data(value.utf8)
    item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    return SecItemAdd(item as CFDictionary, nil)
  }
}
