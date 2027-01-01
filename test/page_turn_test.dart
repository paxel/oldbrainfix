import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/page_turn.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'open_settings.dart';
import 'turned.dart';

/// A Note with a table or code turns sideways with a button of its page's
/// bar (obf-1420); the PDF viewer's is in `pdf_viewer_test.dart`.
void main() {
  const table = '| a | b |\n| --- | --- |\n| 1 | 2 |';
  late Store store;
  late Notes notes;

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 11, 23, 8))
      ..starterSetOffered = true;
    notes = Notes(store);
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> open(WidgetTester tester, String title) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await swipeToAreas(tester);
    await tester.tap(find.byTooltip('All Notes'));
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining(title).first);
    await tester.pumpAndSettle();
  }

  test('a table, a code block and a whole text as code are wide', () {
    expect(holdsWide(TextFormats.markdown, 'Meters\n\n$table'), isTrue);
    expect(holdsWide(TextFormats.markdown, 'Do\n\n```\nls\n```'), isTrue);
    expect(holdsWide(TextFormats.code, 'ls'), isTrue);
    expect(holdsWide(TextFormats.markdown, '# Milk\n\n- oat'), isFalse);
    expect(holdsWide(TextFormats.plain, table), isFalse);
  });

  testWidgets('a Note with a table has the button, which turns it and, '
      'left, gives the phone its way back', (tester) async {
    final turned = watchTurns(tester);
    notes.edit(
      notes.capture('Meters').id,
      'Meters\n\n$table',
      format: TextFormats.markdown,
    );
    await open(tester, 'Meters');
    await tester.tap(key('page-turn'));
    expect(turned, [sideways]);
    // The bar is laid out anew on its side; the page stays turned.
    tester.view.physicalSize = const Size(800, 400);
    await tester.pumpAndSettle();
    expect(turned, [sideways]);
    expect(find.byTooltip('Turn upright'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(turned, [sideways, <String>[]]);
  });

  testWidgets('a Note without one has no button; its Section with a table '
      'gives it one', (tester) async {
    notes.capture('Bread');
    final note = notes.capture('Milk');
    notes.amend(note.id, table, format: TextFormats.markdown);
    await open(tester, 'Bread');
    expect(key('page-turn'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.longPress(find.textContaining('Milk').first);
    await tester.pumpAndSettle();
    expect(key('page-turn'), findsOneWidget);
  });
}
