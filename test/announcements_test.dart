import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// Height of the fake status bar, in logical pixels.
const statusBar = 24.0;

void main() {
  late Announcements announcements;

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.padding = FakeViewPadding(
      top: statusBar * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.reset);
    final store = Store.inMemory()..starterSetOffered = true;
    addTearDown(store.close);
    announcements = Announcements();
    addTearDown(announcements.dispose);
    await tester.pumpWidget(
      OldBrainFixApp(store: store, announcements: announcements),
    );
  }

  Rect strip(WidgetTester tester, String text) => tester.getRect(
    find.ancestor(of: find.text(text), matching: find.byType(Material)).first,
  );

  testWidgets('shows at the top under the status bar, pushing the page down', (
    tester,
  ) async {
    await pumpApp(tester);
    final barBefore = tester.getRect(find.byType(AppBar));
    expect(barBefore.top, 0);

    announcements.announce('Saved');
    await tester.pumpAndSettle();

    final line = strip(tester, 'Saved');
    expect(line.top, 0);
    expect(
      tester.getRect(find.text('Saved')).top,
      greaterThanOrEqualTo(statusBar),
    );
    final bar = tester.getRect(find.byType(AppBar));
    expect(bar.top, line.bottom, reason: 'the page sits right below it');
    expect(
      bar.height,
      barBefore.height - statusBar,
      reason: 'the page does not pad for the status bar a second time',
    );
  });

  testWidgets('one at a time; a tap shows the next', (tester) async {
    await pumpApp(tester);
    announcements
      ..announce('first')
      ..announce('second');
    await tester.pumpAndSettle();
    expect(find.text('first'), findsOneWidget);
    expect(find.text('second'), findsNothing);

    await tester.tap(find.text('first'));
    await tester.pumpAndSettle();
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);

    await tester.tap(find.text('second'));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
    expect(tester.getRect(find.byType(AppBar)).top, 0);
  });

  testWidgets('never as a snackbar or from the bottom', (tester) async {
    await pumpApp(tester);
    announcements.announce('Saved');
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(
      tester.getRect(find.text('Saved')).bottom,
      lessThan(
        tester.view.physicalSize.height / tester.view.devicePixelRatio / 4,
      ),
    );
  });

  group('an offer to undo (#268)', () {
    testWidgets('shows "Undo" at its end, and its tap undoes once', (
      tester,
    ) async {
      await pumpApp(tester);
      var undone = 0;
      announcements.offerUndo('Line deleted', () => undone++);
      await tester.pumpAndSettle();
      expect(find.text('Line deleted'), findsOneWidget);
      expect(find.byKey(const ValueKey('announcement-undo')), findsOneWidget);
      expect(
        tester.getRect(find.text('Undo')).left,
        greaterThan(tester.getRect(find.text('Line deleted')).right),
      );
      // A screen reader hears what the tap does.
      final strip = tester.widget<Semantics>(
        find.ancestor(
          of: find.text('Line deleted'),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
        ),
      );
      expect(strip.properties.hintOverrides?.onTapHint, 'Undo');

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(undone, 1);
      expect(find.text('Line deleted'), findsNothing);
    });

    testWidgets('goes by itself after ten seconds without undoing, and the '
        'next one shows', (tester) async {
      await pumpApp(tester);
      var undone = 0;
      announcements
        ..announce('Saved')
        ..offerUndo('Line deleted', () => undone++);
      await tester.pumpAndSettle();
      // It shows before what waits.
      expect(find.text('Line deleted'), findsOneWidget);
      expect(find.text('Saved'), findsNothing);
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('Line deleted'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Line deleted'), findsNothing);
      expect(undone, 0);
      // What waited never goes by itself.
      expect(find.text('Saved'), findsOneWidget);
      await tester.pump(const Duration(seconds: 30));
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('a newer offer takes the place of the one before, with its '
        'own ten seconds', (tester) async {
      await pumpApp(tester);
      final undone = <String>[];
      announcements.offerUndo('Line deleted', () => undone.add('line'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 6));
      announcements.offerUndo('Entry deleted', () => undone.add('entry'));
      await tester.pumpAndSettle();
      expect(find.text('Line deleted'), findsNothing);
      expect(find.text('Entry deleted'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('Entry deleted'), findsOneWidget);
      await tester.tap(find.text('Entry deleted'));
      await tester.pumpAndSettle();
      expect(undone, ['entry']);
      expect(announcements.visible, isNull);
    });
  });

  group('another offer (obf-1070)', () {
    testWidgets('shows its word at its end, and its tap runs it without '
        'counting an undo', (tester) async {
      await pumpApp(tester);
      var shown = 0;
      announcements.offer('Made, hidden by the filter', 'Show', () => shown++);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('announcement-offer')), findsOneWidget);
      expect(find.byKey(const ValueKey('announcement-undo')), findsNothing);
      expect(
        tester.getRect(find.text('Show')).left,
        greaterThan(
          tester.getRect(find.text('Made, hidden by the filter')).right,
        ),
      );
      final strip = tester.widget<Semantics>(
        find.ancestor(
          of: find.text('Made, hidden by the filter'),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.liveRegion == true,
          ),
        ),
      );
      expect(strip.properties.hintOverrides?.onTapHint, 'Show');

      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
      expect(shown, 1);
      expect(announcements.undone.value, 0);
      expect(find.text('Made, hidden by the filter'), findsNothing);
    });

    testWidgets('goes by itself after ten seconds, before what waits, and '
        'takes the place of an offer to undo', (tester) async {
      await pumpApp(tester);
      var shown = 0;
      var undone = 0;
      announcements
        ..announce('Saved')
        ..offerUndo('Line deleted', () => undone++)
        ..offer('Made, hidden by the filter', 'Show', () => shown++);
      await tester.pumpAndSettle();
      expect(find.text('Made, hidden by the filter'), findsOneWidget);
      expect(find.text('Line deleted'), findsNothing);
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('Made, hidden by the filter'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Made, hidden by the filter'), findsNothing);
      expect((shown, undone), (0, 0));
      expect(find.text('Saved'), findsOneWidget);
    });
  });
}
