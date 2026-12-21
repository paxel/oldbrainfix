import 'package:flutter_test/flutter_test.dart';

/// Opens every Area and Topic Merge into… shows folded (obf-1371), so
/// each Note it offers is on the page.
Future<void> unfoldMergeInto(WidgetTester tester) async {
  while (find.byTooltip('Show its Notes').evaluate().isNotEmpty) {
    await tester.tap(find.byTooltip('Show its Notes').first);
    await tester.pumpAndSettle();
  }
}
