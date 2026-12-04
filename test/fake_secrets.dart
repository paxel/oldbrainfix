import 'package:oldbrainfix/src/secrets_platform.dart';

/// The phone's secure storage as the tests have it: what was kept, by
/// name, and while [refuses], nothing kept.
class FakeSecrets implements SecretsPlatform {
  final kept = <String, String>{};
  var refuses = false;
  var writes = 0;

  @override
  Future<String?> read(String name) async => kept[name];

  @override
  Future<bool> write(String name, String? value) async {
    writes++;
    if (refuses) return false;
    if (value == null) {
      kept.remove(name);
    } else {
      kept[name] = value;
    }
    return true;
  }
}
