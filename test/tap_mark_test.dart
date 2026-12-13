import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/look.dart';
import 'package:oldbrainfix/src/tap_mark.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'open_capture.dart';
import 'open_settings.dart';

void main() {
  final mark = find.byKey(const ValueKey('tapMark'));

  /// A page with a text, an outlined and an icon button, a card's tap
  /// and a button that opens a dialog with a button, under the look's
  /// theme marking the taps into [marks].
  Widget page(TapMarks marks) => MaterialApp(
    theme: lookTheme(
      Brightness.light,
      tapMarks: TapMarkSplashFactory(marks.show),
    ),
    builder: (context, child) =>
        TapMarkLayer(marks: marks, child: child ?? const SizedBox()),
    home: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(
          actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.redo))],
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(onPressed: () {}, child: const Text('text')),
              OutlinedButton(onPressed: () {}, child: const Text('outlined')),
              IconButton(onPressed: () {}, icon: const Icon(Icons.undo)),
              InkWell(onTap: () {}, child: const Text('card')),
              FilledButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    actions: [
                      TextButton(onPressed: () {}, child: const Text('in')),
                    ],
                  ),
                ),
                child: const Text('dialog'),
              ),
            ],
          ),
        ),
        floatingActionButton: TapMarked(
          child: FloatingActionButton(
            onPressed: () {},
            child: const Icon(Icons.add),
          ),
        ),
      ),
    ),
  );

  testWidgets('a tap on each kind of button shows a green "!" above the '
      'finger that grows, fades and goes after 0.9 s', (tester) async {
    final marks = TapMarks();
    addTearDown(marks.dispose);
    await tester.pumpWidget(page(marks));
    for (final button in [
      find.text('text'),
      find.text('outlined'),
      find.byIcon(Icons.undo),
      find.byIcon(Icons.add),
    ]) {
      final at = tester.getCenter(button);
      await tester.tap(button);
      await tester.pump();
      expect(mark, findsOneWidget, reason: '$button');
      final icon = tester.widget<Icon>(mark);
      expect(icon.icon, Icons.priority_high);
      expect(icon.size, 56);
      expect(icon.color, Colors.green.shade600);
      expect(tester.getCenter(mark).dy, lessThan(at.dy - 40));
      expect((tester.getCenter(mark).dx - at.dx).abs(), lessThan(1));
      final fade = tester.widget<FadeTransition>(
        find.ancestor(of: mark, matching: find.byType(FadeTransition)),
      );
      await tester.pump(const Duration(milliseconds: 450));
      expect(fade.opacity.value, inExclusiveRange(0, 1));
      await tester.pump(const Duration(milliseconds: 500));
      expect(mark, findsNothing);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('on the iPhone too, with its own ink', (tester) async {
    final marks = TapMarks();
    addTearDown(marks.dispose);
    await tester.pumpWidget(page(marks));
    await tester.tap(find.text('outlined'));
    await tester.pump();
    expect(mark, findsOneWidget);
    await tester.pumpAndSettle();
    expect(mark, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('above a button of the top bar it stays on the screen', (
    tester,
  ) async {
    final marks = TapMarks();
    addTearDown(marks.dispose);
    await tester.pumpWidget(page(marks));
    await tester.tap(find.byIcon(Icons.redo));
    await tester.pump();
    final at = tester.getRect(mark);
    expect(at.top, greaterThanOrEqualTo(0));
    expect(
      at.right,
      lessThanOrEqualTo(tester.getSize(find.byType(Scaffold)).width),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('a tap on a card, which opens something, shows one too '
      '(obf-1204)', (tester) async {
    final marks = TapMarks();
    addTearDown(marks.dispose);
    await tester.pumpWidget(page(marks));
    await tester.tap(find.text('card'));
    await tester.pump();
    expect(mark, findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('shows over a dialog', (tester) async {
    final marks = TapMarks();
    addTearDown(marks.dispose);
    await tester.pumpWidget(page(marks));
    await tester.tap(find.text('dialog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('in'));
    await tester.pump();
    expect(mark, findsOneWidget);
    // The layer holds the app's navigator, the dialog's route too.
    expect(
      find.descendant(
        of: find.byType(TapMarkLayer),
        matching: find.byType(AlertDialog),
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(mark, findsNothing);
  });

  testWidgets('with animations removed it stands still and goes after '
      '0.9 s', (tester) async {
    final marks = TapMarks();
    addTearDown(marks.dispose);
    // The system's "remove animations".
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(page(marks));
    await tester.tap(find.text('text'));
    await tester.pump();
    expect(mark, findsOneWidget);
    expect(
      find.ancestor(of: mark, matching: find.byType(FadeTransition)),
      findsNothing,
    );
    expect(
      find.ancestor(of: mark, matching: find.byType(ScaleTransition)),
      findsNothing,
    );
    // Not cut short as other animations are then.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(mark, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(mark, findsNothing);
  });

  group('every tap that does something (obf-1204)', () {
    /// A page with a menu, chips, a switch, a checkbox that selects, a
    /// row with a checkbox, radio buttons, a text field, a card and
    /// controls that are off, under the look's theme marking the taps
    /// into [marks].
    Widget controls(TapMarks marks, List<String> picked) => MaterialApp(
      theme: lookTheme(
        Brightness.light,
        tapMarks: TapMarkSplashFactory(marks.show),
      ),
      builder: (context, child) =>
          TapMarkLayer(marks: marks, child: child ?? const SizedBox()),
      home: _Controls(picked: picked),
    );

    /// Room for all of them.
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<void> tapsOnce(WidgetTester tester, Finder target) async {
      await tester.tap(target);
      await tester.pump();
      expect(mark, findsOneWidget, reason: '$target');
      await tester.pumpAndSettle();
      expect(mark, findsNothing);
    }

    testWidgets('a menu entry, a chip, a switch, a checkbox, a selection, '
        'a row and a radio each show one "!"', (tester) async {
      final marks = TapMarks();
      addTearDown(marks.dispose);
      final picked = <String>[];
      tall(tester);
      await tester.pumpWidget(controls(marks, picked));
      await tester.tap(find.byKey(const ValueKey('menu')));
      await tester.pumpAndSettle();
      await tapsOnce(tester, find.text('entry'));
      expect(picked, ['entry']);
      for (final target in [
        find.text('filter'),
        find.text('action'),
        find.byKey(const ValueKey('switch')),
        find.byKey(const ValueKey('box')),
        find.byKey(const ValueKey('select')),
        // The row's ink and its box's change: one "!".
        find.text('row'),
        find.descendant(
          of: find.byKey(const ValueKey('row-tile')),
          matching: find.byType(Checkbox),
        ),
        find.text('second'),
        find.descendant(
          of: find.byKey(const ValueKey('first')),
          matching: find.byType(Radio<int>),
        ),
        find.text('card'),
      ]) {
        await tapsOnce(tester, target);
      }
      expect(picked, [
        'entry',
        'filter',
        'action',
        'switch',
        'box',
        'select',
        'row',
        'row',
        'radio',
        'radio',
        'card',
      ]);
    });

    testWidgets('one that is off, a text field and a scroll show none', (
      tester,
    ) async {
      final marks = TapMarks();
      addTearDown(marks.dispose);
      final picked = <String>[];
      tall(tester);
      await tester.pumpWidget(controls(marks, picked));
      for (final target in [
        find.text('chip off'),
        find.byKey(const ValueKey('switch-off')),
        find.byKey(const ValueKey('box-off')),
        find.byType(TextField),
      ]) {
        await tester.tap(target, warnIfMissed: false);
        await tester.pump();
        expect(mark, findsNothing, reason: '$target');
        await tester.pumpAndSettle();
      }
      expect(picked, isEmpty);
      await tester.drag(find.text('card'), const Offset(0, -200));
      await tester.pump();
      expect(mark, findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('a switch in Settings off shows none, for a control without '
        'ink either', (tester) async {
      final marks = TapMarks(on: () => false);
      addTearDown(marks.dispose);
      final picked = <String>[];
      tall(tester);
      await tester.pumpWidget(controls(marks, picked));
      for (final target in [
        find.text('filter'),
        find.byKey(const ValueKey('switch')),
        find.text('card'),
      ]) {
        await tester.tap(target);
        await tester.pump();
        expect(mark, findsNothing, reason: '$target');
        await tester.pumpAndSettle();
      }
      expect(picked, ['filter', 'switch', 'card']);
    });
  });

  group('the work of a tap (obf-1204)', () {
    /// A page whose button starts [work], tracked.
    Widget workPage(TapMarks marks, Future<Object?> Function() work) =>
        MaterialApp(
          theme: lookTheme(
            Brightness.light,
            tapMarks: TapMarkSplashFactory(marks.show),
          ),
          builder: (context, child) =>
              TapMarkLayer(marks: marks, child: child ?? const SizedBox()),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => unawaited(
                    TapMarks.track(
                      context,
                      work(),
                    ).then((_) {}, onError: (Object _) {}),
                  ),
                  child: const Text('work'),
                ),
              ),
            ),
          ),
        );

    final error = lookTheme(Brightness.light).colorScheme.error;

    /// Taps "work", lets [took] pass and gives the colours of the marks
    /// shown then, oldest first.
    Future<List<Color?>> tapAndWait(
      WidgetTester tester,
      TapMarks marks,
      Duration took,
      Future<Object?> Function() work,
    ) async {
      await tester.pumpWidget(workPage(marks, work));
      final at = tester.getCenter(find.text('work'));
      await tester.tap(find.text('work'));
      await tester.pump(took);
      await tester.pump();
      final colours = [
        for (final icon in tester.widgetList<Icon>(mark)) icon.color,
      ];
      // The second where the first was, both above the finger.
      for (final shown in tester.widgetList<Icon>(mark)) {
        final centre = tester.getCenter(find.byWidget(shown));
        expect((centre.dx - at.dx).abs(), lessThan(1));
      }
      await tester.pumpAndSettle();
      expect(mark, findsNothing);
      return colours;
    }

    testWidgets('work that takes longer than half a second shows a second '
        'green "!" when it is done', (tester) async {
      final marks = TapMarks();
      addTearDown(marks.dispose);
      final colours = await tapAndWait(
        tester,
        marks,
        const Duration(milliseconds: 600),
        () => Future<void>.delayed(const Duration(milliseconds: 600)),
      );
      expect(colours, [Colors.green.shade600, Colors.green.shade600]);
    });

    testWidgets('a red one when it fails or ends as false', (tester) async {
      final marks = TapMarks();
      addTearDown(marks.dispose);
      expect(
        await tapAndWait(
          tester,
          marks,
          const Duration(milliseconds: 600),
          () => Future<void>.delayed(
            const Duration(milliseconds: 600),
            () => throw StateError('broken'),
          ),
        ),
        [Colors.green.shade600, error],
      );
      expect(
        await tapAndWait(
          tester,
          marks,
          const Duration(milliseconds: 600),
          () => Future.delayed(const Duration(milliseconds: 600), () => false),
        ),
        [Colors.green.shade600, error],
      );
    });

    testWidgets('work done within half a second shows no second one', (
      tester,
    ) async {
      final marks = TapMarks();
      addTearDown(marks.dispose);
      final colours = await tapAndWait(
        tester,
        marks,
        const Duration(milliseconds: 300),
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      expect(colours, [Colors.green.shade600]);
    });

    testWidgets('none with the switch in Settings off', (tester) async {
      final marks = TapMarks(on: () => false);
      addTearDown(marks.dispose);
      final colours = await tapAndWait(
        tester,
        marks,
        const Duration(milliseconds: 600),
        () => Future<void>.delayed(const Duration(milliseconds: 600)),
      );
      expect(colours, isEmpty);
    });

    testWidgets('without the layer the work only runs', (tester) async {
      var ran = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => FilledButton(
              onPressed: () => unawaited(
                TapMarks.track(
                  context,
                  Future<void>.delayed(const Duration(milliseconds: 600)),
                ).then((_) => ran = true),
              ),
              child: const Text('work'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('work'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(ran, isTrue);
      expect(mark, findsNothing);
    });
  });

  group('the app', () {
    late Store store;

    setUp(() => store = Store.inMemory()..starterSetOffered = true);
    tearDown(() => store.close());

    testWidgets('marks the Dashboard\'s Text from the start; Settings ▸ '
        'Look switches it off for this Device', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(OldBrainFixApp(store: store, tapMarks: true));
      await tester.pumpAndSettle();
      await showDashboard(tester);
      await revealOnDashboard(tester, quickButton('text'));
      await tester.tap(quickButton('text'));
      await tester.pump();
      expect(mark, findsOneWidget);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await openSettingsPage(tester, SettingsPage.look);
      final toggle = find.byKey(const ValueKey('tapMarks'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(find.text('Show taps'), findsOneWidget);
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(store.localSetting(tapMarksOffKey), 'true');
      expect(mark, findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await showDashboard(tester);
      await revealOnDashboard(tester, quickButton('text'));
      await tester.tap(quickButton('text'));
      await tester.pump();
      expect(mark, findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('shows none where it was not started with them, as in tests '
        'and screenshots', (tester) async {
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await showDashboard(tester);
      await revealOnDashboard(tester, quickButton('text'));
      await tester.tap(quickButton('text'));
      await tester.pump();
      expect(mark, findsNothing);
      await tester.pumpAndSettle();
    });
  });
}

/// The controls of [main]'s "every tap" tests; [picked] says which did
/// something, in order.
class _Controls extends StatefulWidget {
  final List<String> picked;

  const _Controls({required this.picked});

  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  var _on = false;
  var _box = false;
  var _selected = false;
  var _row = false;
  var _radio = 1;

  void _did(String what) => setState(() => widget.picked.add(what));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        PopupMenuButton<String>(
          key: const ValueKey('menu'),
          onSelected: _did,
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'entry', child: Text('entry')),
          ],
        ),
      ],
    ),
    body: ListView(
      children: [
        Wrap(
          children: [
            FilterChip(
              label: const Text('filter'),
              selected: false,
              onSelected: (_) => _did('filter'),
            ),
            ActionChip(
              label: const Text('action'),
              onPressed: () => _did('action'),
            ),
            const ActionChip(label: Text('chip off')),
          ],
        ),
        SwitchBelow(
          switchKey: const ValueKey('switch'),
          title: const Text('switch'),
          value: _on,
          onChanged: (on) {
            _on = on;
            _did('switch');
          },
        ),
        const SwitchBelow(
          switchKey: ValueKey('switch-off'),
          title: Text('switch off'),
          value: false,
          onChanged: null,
        ),
        StartCheckbox(
          boxKey: const ValueKey('box'),
          value: _box,
          onChanged: (on) {
            _box = on;
            _did('box');
          },
        ),
        const StartCheckbox(
          boxKey: ValueKey('box-off'),
          value: false,
          onChanged: null,
        ),
        // A card ticked into a selection, as the lists do.
        Checkbox(
          key: const ValueKey('select'),
          value: _selected,
          onChanged: markedChange(context, (on) {
            _selected = on ?? false;
            _did('select');
          }),
        ),
        CheckboxListTile(
          key: const ValueKey('row-tile'),
          controlAffinity: ListTileControlAffinity.leading,
          value: _row,
          title: const Text('row'),
          onChanged: markedChange(context, (on) {
            _row = on ?? false;
            _did('row');
          }),
        ),
        RadioColumn<int>(
          value: _radio,
          options: const [
            RadioOption(key: ValueKey('first'), value: 1, title: Text('first')),
            RadioOption(value: 2, title: Text('second')),
          ],
          onChanged: (picked) {
            _radio = picked;
            _did('radio');
          },
        ),
        const TextField(),
        InkWell(
          onTap: () => _did('card'),
          child: const SizedBox(height: 300, child: Text('card')),
        ),
      ],
    ),
  );
}
