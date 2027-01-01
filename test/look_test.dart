import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/look.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/question_mark_background.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'open_settings.dart';

void main() {
  Store openStore() {
    final store = Store.inMemory()..starterSetOffered = true;
    addTearDown(store.close);
    return store;
  }

  void systemBrightness(WidgetTester tester, Brightness brightness) {
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  Brightness shownBrightness(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(AgendaScreen))).brightness;

  Finder background() => find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is QuestionMarkPainter,
  );

  QuestionMarkPainter painter(WidgetTester tester) =>
      tester.widget<CustomPaint>(background()).painter as QuestionMarkPainter;

  group('theme', () {
    for (final brightness in Brightness.values) {
      testWidgets('follows the system when it is $brightness', (tester) async {
        systemBrightness(tester, brightness);
        await tester.pumpWidget(OldBrainFixApp(store: openStore()));
        expect(shownBrightness(tester), brightness);
        expect(painter(tester).tones, LookTones.of(brightness));
      });
    }

    testWidgets('a Device override to light beats a dark system', (
      tester,
    ) async {
      systemBrightness(tester, Brightness.dark);
      final store = openStore()..themeChoice = ThemeChoice.light;
      await tester.pumpWidget(OldBrainFixApp(store: store));
      expect(shownBrightness(tester), Brightness.light);
    });

    testWidgets('a Device override to dark beats a light system', (
      tester,
    ) async {
      systemBrightness(tester, Brightness.light);
      final store = openStore()..themeChoice = ThemeChoice.dark;
      await tester.pumpWidget(OldBrainFixApp(store: store));
      expect(shownBrightness(tester), Brightness.dark);
    });

    testWidgets('the accent is teal in both', (tester) async {
      for (final brightness in Brightness.values) {
        final accent = lookTheme(brightness).colorScheme.primary;
        final hue = HSLColor.fromColor(accent).hue;
        expect(hue, inInclusiveRange(165, 185), reason: '$brightness');
      }
    });
  });

  group('colours', () {
    test('light mode: a light teal ground, marks a touch darker', () {
      const t = LookTones.light;
      expect(HSLColor.fromColor(t.background).hue, inInclusiveRange(160, 190));
      expect(t.background.computeLuminance(), greaterThan(0.6));
      expect(
        t.mark.computeLuminance(),
        lessThan(t.background.computeLuminance()),
      );
      expect(contrast(t.mark, t.background), lessThan(1.2));
    });

    test('dark mode: an anthracite ground, marks a touch brighter', () {
      const t = LookTones.dark;
      expect(t.background.computeLuminance(), lessThan(0.05));
      expect(
        t.mark.computeLuminance(),
        greaterThan(t.background.computeLuminance()),
      );
      expect(contrast(t.mark, t.background), lessThan(1.2));
    });

    test('cards stand out from the ground and the marks (ratio >= 1.2)', () {
      for (final t in [LookTones.light, LookTones.dark]) {
        expect(contrast(t.card, t.background), greaterThanOrEqualTo(1.2));
        expect(contrast(t.card, t.mark), greaterThanOrEqualTo(1.2));
      }
    });
  });

  testWidgets('the + and the announcement strip stand out (ratio >= 3)', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      final tones = LookTones.of(brightness);
      final theme = lookTheme(brightness);
      final fills = {
        'fab': theme.floatingActionButtonTheme.backgroundColor,
        'strip': theme.colorScheme.primary,
      };
      for (final MapEntry(:key, :value) in fills.entries) {
        expect(value, isNotNull, reason: key);
        if (value == null) continue;
        expect(
          contrast(value, tones.background),
          greaterThanOrEqualTo(3),
          reason: '$key on the $brightness ground',
        );
        expect(
          contrast(value, tones.mark),
          greaterThanOrEqualTo(3),
          reason: '$key on the $brightness marks',
        );
      }
    }
  });

  testWidgets('the background paints the ground and question marks', (
    tester,
  ) async {
    systemBrightness(tester, Brightness.light);
    await tester.pumpWidget(OldBrainFixApp(store: openStore()));
    expect(
      tester.renderObject(background()),
      paints
        ..rect(color: LookTones.light.background)
        ..path(color: LookTones.light.mark),
    );
  });

  testWidgets('a Note is an embossed card, not a list tile', (tester) async {
    systemBrightness(tester, Brightness.light);
    final store = openStore();
    Notes(store).capture('nees mor sauce');
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await swipeToAreas(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('All Notes'));
    await tester.pumpAndSettle();

    expect(find.byType(ListTile), findsNothing);
    final card = find.ancestor(
      of: find.text('nees mor sauce'),
      matching: find.byType(NoteCard),
    );
    expect(card, findsOneWidget);
    final box = tester.widget<DecoratedBox>(
      find.descendant(of: card, matching: find.byType(DecoratedBox)).first,
    );
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.color, LookTones.light.card);
    expect(decoration.boxShadow, hasLength(2));
  });

  group('parallax', () {
    /// Scrolls an Agenda long enough to scroll; returns by how much.
    Future<double> scrollNotes(WidgetTester tester) async {
      final store = openStore();
      final routines = Routines(store);
      for (var i = 0; i < 40; i++) {
        routines.create(
          'thought $i',
          Schedule(
            start: Day(2000, 1, 1),
            rule: Recurrence.parse('FREQ=DAILY'),
          ),
        );
      }
      await tester.pumpWidget(OldBrainFixApp(store: store));
      expect(painter(tester).shift, 0);
      // The Agenda's list, inside the pages it shares with the Areas list.
      final list = find
          .descendant(
            of: find.byType(AgendaScreen),
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            ),
          )
          .first;
      await tester.drag(list, const Offset(0, -600));
      await tester.pumpAndSettle();
      return tester.state<ScrollableState>(list).position.pixels;
    }

    testWidgets('the marks move slower than the page', (tester) async {
      final scrolled = await scrollNotes(tester);
      expect(scrolled, greaterThan(0));
      expect(painter(tester).shift, closeTo(scrolled * parallaxFactor, 0.01));
      expect(painter(tester).shift, lessThan(scrolled));
    });

    testWidgets('stops when the system removes animations', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final scrolled = await scrollNotes(tester);
      expect(scrolled, greaterThan(0));
      expect(painter(tester).shift, 0);
    });
  });

  group('radio column', () {
    Future<List<int>> pump(WidgetTester tester, {bool enabled = true}) async {
      final picks = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: RadioColumn<int>(
              value: 1,
              options: [
                for (final n in [1, 2])
                  RadioOption(value: n, title: Text('$n')),
              ],
              onChanged: enabled ? picks.add : null,
            ),
          ),
        ),
      );
      return picks;
    }

    testWidgets('a tap picks another option, not the chosen one', (
      tester,
    ) async {
      final picks = await pump(tester);
      await tester.tap(find.text('1'));
      await tester.tap(find.text('2'));
      expect(picks, [2]);
    });

    testWidgets('without onChanged nothing changes', (tester) async {
      final picks = await pump(tester, enabled: false);
      await tester.tap(find.text('2'));
      expect(picks, isEmpty);
    });
  });

  group('choice chips', () {
    Future<List<int>> pump(WidgetTester tester, {bool enabled = true}) async {
      final picks = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: ChoiceChips<int>(
              value: 1,
              options: [
                for (final n in [1, 2, 3])
                  RadioOption(value: n, title: Text('$n')),
              ],
              onChanged: enabled ? picks.add : null,
            ),
          ),
        ),
      );
      return picks;
    }

    testWidgets('one chip per option, only the chosen one selected', (
      tester,
    ) async {
      await pump(tester);
      final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
      expect(chips.map((c) => c.selected), [true, false, false]);
      expect(find.byType(Radio<int>), findsNothing);
    });

    testWidgets('a tap picks another option, not the chosen one', (
      tester,
    ) async {
      final picks = await pump(tester);
      await tester.tap(find.text('1'));
      await tester.tap(find.text('3'));
      expect(picks, [3]);
    });

    testWidgets('without onChanged nothing changes', (tester) async {
      final picks = await pump(tester, enabled: false);
      await tester.tap(find.text('2'));
      expect(picks, isEmpty);
    });

    testWidgets('a screen reader hears a group of selectable buttons', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      final group = tester.getSemantics(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics && w.properties.role == SemanticsRole.radioGroup,
        ),
      );
      expect(group.getSemanticsData().role, SemanticsRole.radioGroup);
      expect(
        tester.getSemantics(find.text('1')),
        matchesSemantics(
          label: '1',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          isInMutuallyExclusiveGroup: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('2')),
        matchesSemantics(
          label: '2',
          isButton: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      semantics.dispose();
    });
  });

  // Without a child the grown box is what a proxy box without one is
  // (#230): as small as allowed, with nothing to measure or hit.
  testWidgets('a grown box without a child is as small as allowed', (
    tester,
  ) async {
    await tester.pumpWidget(
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 10, minHeight: 5),
          child: const _Childless(),
        ),
      ),
    );
    final box = tester.renderObject<RenderGrown>(find.byType(_Childless));
    expect(box.size, const Size(10, 5));
    expect(
      box.getDryLayout(const BoxConstraints(minWidth: 3, minHeight: 4)),
      const Size(3, 4),
    );
    expect(box.getMinIntrinsicWidth(100), 0);
    expect(box.getMaxIntrinsicWidth(100), 0);
    expect(box.getMinIntrinsicHeight(100), 0);
    expect(box.getMaxIntrinsicHeight(100), 0);
    expect(
      box.hitTestChildren(BoxHitTestResult(), position: const Offset(1, 1)),
      isFalse,
    );
  });

  group('pushed pages (#243)', () {
    test('slide in as on iOS on the iPhone; Android keeps its own', () {
      final builders = lookTheme(Brightness.light)
          .pageTransitionsTheme
          .builders;
      expect(
        builders[TargetPlatform.iOS],
        isA<CupertinoPageTransitionsBuilder>(),
      );
      expect(
        builders[TargetPlatform.android].runtimeType,
        const PageTransitionsTheme()
            .builders[TargetPlatform.android]
            .runtimeType,
      );
    });

    /// A page pushed over a first one, as the app pushes its pages, and
    /// a drag from the left edge to the right.
    Future<void> swipeBackFromTheEdge(
      WidgetTester tester,
      TargetPlatform platform,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: lookTheme(Brightness.light).copyWith(platform: platform),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const Scaffold(body: Center(child: Text('pushed'))),
                  ),
                ),
                child: const Text('first'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('first'));
      await tester.pumpAndSettle();
      expect(find.text('pushed'), findsOneWidget);
      await tester.dragFrom(const Offset(5, 300), const Offset(500, 0));
      await tester.pumpAndSettle();
    }

    testWidgets('go back with the edge swipe on the iPhone', (tester) async {
      await swipeBackFromTheEdge(tester, TargetPlatform.iOS);
      expect(find.text('pushed'), findsNothing);
      expect(find.text('first'), findsOneWidget);
    });

    testWidgets('stay on Android, where the system takes the back gesture', (
      tester,
    ) async {
      await swipeBackFromTheEdge(tester, TargetPlatform.android);
      expect(find.text('pushed'), findsOneWidget);
    });
  });

  group('design system (obf-1081)', () {
    Future<ColorScheme> show(
      WidgetTester tester,
      Brightness brightness,
      Widget child,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: lookTheme(brightness),
          home: Scaffold(body: Center(child: child)),
        ),
      );
      return Theme.of(tester.element(find.byType(Scaffold))).colorScheme;
    }

    Material materialIn(WidgetTester tester, Type type) => tester.widget(
      find.descendant(of: find.byType(type), matching: find.byType(Material)),
    );

    for (final brightness in Brightness.values) {
      testWidgets('an outlined button has a tonal fill and a 1 px outline in '
          'the $brightness look', (tester) async {
        final scheme = await show(
          tester,
          brightness,
          OutlinedButton(onPressed: () {}, child: const Text('Open')),
        );
        final material = materialIn(tester, OutlinedButton);
        // Set off from the light ground, which Material's tone is not
        // (obf-1106); the dark look keeps it.
        if (brightness == Brightness.light) {
          expect(material.color, lightButtonFill);
          expect(material.color, isNot(LookTones.light.background));
          expect(material.color, isNot(LookTones.light.mark));
        } else {
          expect(material.color, scheme.secondaryContainer);
        }
        final side = (material.shape as OutlinedBorder).side;
        expect(side.width, 1);
        expect(side.color, scheme.outline);
        expect(material.textStyle?.color, scheme.onSecondaryContainer);
      });

      testWidgets('a button that deletes is filled on the error colour in '
          'the $brightness look', (tester) async {
        final scheme = await show(
          tester,
          brightness,
          DestructiveButton(onPressed: () {}, child: const Text('Delete')),
        );
        final material = materialIn(tester, DestructiveButton);
        expect(material.color, scheme.error);
        expect(material.textStyle?.color, scheme.onError);
      });

      testWidgets('a chip is a full pill, 32 high inside its outline, in '
          'the $brightness look', (tester) async {
        await show(
          tester,
          brightness,
          FilterChip(label: const Text('#home'), onSelected: (_) {}),
        );
        final pill = find
            .descendant(
              of: find.byType(FilterChip),
              matching: find.byType(Material),
            )
            .first;
        expect(tester.widget<Material>(pill).shape, isA<StadiumBorder>());
        // 32 inside the outline, 1 px of it above and below.
        expect(tester.getSize(pill).height, 32 + 2);
      });

      for (final picked in [false, true]) {
        testWidgets('a ${picked ? 'picked' : 'free'} chip has its 1 px '
            'outline in the outline colour in the $brightness look '
            '(obf-1115)', (tester) async {
          final scheme = await show(
            tester,
            brightness,
            FilterChip(
              label: const Text('#home'),
              selected: picked,
              onSelected: (_) {},
            ),
          );
          final pill = find
              .descendant(
                of: find.byType(FilterChip),
                matching: find.byType(Material),
              )
              .first;
          final shape = tester.widget<Material>(pill).shape;
          expect(shape, isA<OutlinedBorder>());
          final side = (shape as OutlinedBorder).side;
          expect(side.width, 1);
          expect(side.style, BorderStyle.solid);
          expect(side.color, scheme.outline);
          expect(tester.getSize(pill).height, 32 + 2);
        });
      }

      testWidgets('a text button with an icon has both in the accent in the '
          '$brightness look', (tester) async {
        await show(
          tester,
          brightness,
          TextButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.content_copy_outlined),
            label: const Text('Copy text'),
          ),
        );
        final accent = LookTones.of(brightness).accent;
        expect(
          IconTheme.of(tester.element(find.byIcon(Icons.content_copy_outlined)))
              .color,
          accent,
        );
        expect(
          DefaultTextStyle.of(tester.element(find.text('Copy text')))
              .style
              .color,
          accent,
        );
      });
    }
  });
}

/// A [RenderGrown] at twice the size, without a child.
class _Childless extends LeafRenderObjectWidget {
  const _Childless();

  @override
  RenderObject createRenderObject(BuildContext context) => RenderGrown(2);
}

/// WCAG contrast ratio of two colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}
