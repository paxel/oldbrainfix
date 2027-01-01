import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const sideways = [
  'DeviceOrientation.landscapeLeft',
  'DeviceOrientation.landscapeRight',
];
const upright = ['DeviceOrientation.portraitUp'];

/// Every way the app asked the phone to lie from now on, in order; empty
/// is the phone's own setting.
List<List<String>> watchTurns(WidgetTester tester) {
  final turned = <List<String>>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'SystemChrome.setPreferredOrientations') {
      turned.add((call.arguments as List).cast<String>());
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return turned;
}
