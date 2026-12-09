import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/relations_view.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';

/// obf-1238 on the phone: a Note's parts below it in its editor as one
/// document, in their order, each with its kind; ordered by a handle or
/// a screen reader's Move up, taken out with Undo; every other Relation
/// under "Related".
void main() {
  late Store store;
  late Notes notes;
  var now = DateTime.utc(2026, 10, 24, 8);

  setUp(() {
    now = DateTime.utc(2026, 10, 24, 8);
    store = Store.inMemory(clock: () => now)..starterSetOffered = true;
    notes = Notes(store);
  });
  tearDown(() => store.close());

  void tick() => now = now.add(const Duration(hours: 1));

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Opens the editor of the Note [id] from the Agenda, on a phone-tall
  /// page.
  Future<void> edit(WidgetTester tester, String id) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, Places(store), notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// The ids of the parts the editor shows, top to bottom.
  List<String> shownParts(WidgetTester tester) {
    final found = [
      for (final element
          in find
              .descendant(
                of: key('parts'),
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget.key is ValueKey<String> &&
                      (widget.key! as ValueKey<String>).value.startsWith(
                        'part-tear:',
                      ),
                ),
              )
              .evaluate())
        (
          (element.widget.key! as ValueKey<String>).value.substring(
            'part-tear:'.length,
          ),
          tester.getTopLeft(find.byWidget(element.widget)).dy,
        ),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final (id, _) in found) id];
  }

  /// A trip with three days as its parts, made one after the other.
  ({String trip, String one, String two, String three}) trip() {
    final trip = notes.capture('Trip to Rome').id;
    tick();
    final one = notes.capture('Day one\nThe Colosseum at nine').id;
    tick();
    final two = notes.capture('Packing\nPassport\nTickets').id;
    Checklists(store).make(two);
    tick();
    final three = notes.capture('Day three').id;
    final relations = Relations(store);
    for (final day in [one, two, three]) {
      relations.relate(day, trip, RelationKinds.partOf);
    }
    return (trip: trip, one: one, two: two, three: three);
  }

  testWidgets('the parts show below the Note in their order with their '
      'kind, and Related lists only the other Relations', (tester) async {
    final made = trip();
    tick();
    final guide = notes.capture('Guide book').id;
    Relations(store).relate(made.trip, guide, RelationKinds.about);
    await edit(tester, made.trip);
    await revealInEditor(tester, key('part:${made.three}'));
    expect(shownParts(tester), [made.one, made.two, made.three]);
    // Each part's text as it reads, no field of its own.
    expect(
      find.descendant(of: key('parts'), matching: find.byType(TextField)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: key('part:${made.one}'),
        matching: find.textContaining('The Colosseum at nine'),
      ),
      findsOneWidget,
    );

    // A Checklist part's Lines tick in place.
    final passport = Checklists(store)
        .byNote(made.two)!
        .lines
        .firstWhere((line) => line.text == 'Passport');
    await revealInEditor(tester, key('checklist-check-${passport.id}'));
    await tap(tester, key('checklist-check-${passport.id}'));
    expect(
      Checklists(store).byNote(made.two)!.line(passport.id)!.checked,
      isTrue,
    );
    expect(
      tester.widget<Checkbox>(key('checklist-check-${passport.id}')).value,
      isTrue,
    );

    // Related lists the rest, under its heading.
    await revealInEditor(tester, key('relations'));
    expect(
      find.descendant(of: key('relations'), matching: find.text('Related')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: key('relations'), matching: find.byType(ListTile)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: key('relations'),
        matching: find.text('About: Guide book'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a drag by the handle writes the new order at once', (
    tester,
  ) async {
    final made = trip();
    await edit(tester, made.trip);
    await revealInEditor(tester, key('part:${made.three}'));
    final handle = key('part-move:${made.one}');
    await tester.ensureVisible(handle);
    await tester.pumpAndSettle();
    // Past the middle of the part below it.
    final down =
        (tester.getSize(key('part:${made.one}')).height +
                tester.getSize(key('part:${made.two}')).height) /
            2 +
        20;
    final drag = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 12; i++) {
      await drag.moveBy(Offset(0, down / 12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await drag.up();
    await tester.pumpAndSettle();
    final order = [made.two, made.one, made.three];
    expect([
      for (final r in Relations(store).partsOf(made.trip)) r.other.id,
    ], order);
    expect(shownParts(tester), order);
  });

  testWidgets("a screen reader's Move up moves a part one place", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final made = trip();
    await edit(tester, made.trip);
    await revealInEditor(tester, key('part:${made.three}'));
    const up = CustomSemanticsAction(label: 'Move up');
    const down = CustomSemanticsAction(label: 'Move down');
    bool has(SemanticsNode node, CustomSemanticsAction action) =>
        node.getSemanticsData().customSemanticsActionIds?.contains(
          CustomSemanticsAction.getIdentifier(action),
        ) ??
        false;
    // The last part: it may move up, not down.
    tester.semantics.customAction(
      find.semantics.byPredicate((node) => has(node, up) && !has(node, down)),
      up,
    );
    await tester.pumpAndSettle();
    final order = [made.one, made.three, made.two];
    expect([
      for (final r in Relations(store).partsOf(made.trip)) r.other.id,
    ], order);
    expect(shownParts(tester), order);
    semantics.dispose();
  });

  testWidgets('a part alone has no handle, with nowhere to move; its first '
      'line opens it', (tester) async {
    final made = trip();
    notes.trash(made.three);
    await edit(tester, made.trip);
    await revealInEditor(tester, key('part:${made.two}'));
    expect(key('part-move:${made.one}'), findsOneWidget);
    Relations(store)
        .remove(made.two, Relations(store).heldBy(made.two).single.id);
    await tester.pumpAndSettle();
    expect(shownParts(tester), [made.one]);
    expect(key('part-move:${made.one}'), findsNothing);

    // Its first line opens it in its own editor.
    await tester.ensureVisible(key('part-open:${made.one}'));
    await tester.pumpAndSettle();
    await tap(tester, key('part-open:${made.one}'));
    expect(
      tester.widget<NoteEditorScreen>(find.byType(NoteEditorScreen)).noteId,
      made.one,
    );
  });

  testWidgets('Take out of this document removes the part at once, and '
      'Undo brings it back', (tester) async {
    final made = trip();
    await edit(tester, made.trip);
    await revealInEditor(tester, key('part-remove:${made.one}'));
    await tap(tester, find.byTooltip('Take out of this document').first);
    expect(Relations(store).heldBy(made.one), isEmpty);
    expect(notes.byId(made.one)?.isTrashed, isFalse);
    expect(find.text('Relation removed'), findsOneWidget);
    expect(shownParts(tester), [made.two, made.three]);

    await tap(tester, find.text('Undo'));
    expect(Relations(store).heldBy(made.one).single.kind, RelationKinds.partOf);
    await revealInEditor(tester, key('part:${made.one}'));
    expect(shownParts(tester), [made.one, made.two, made.three]);
  });

  testWidgets('a Note without parts shows none, its Relations under '
      'Related', (tester) async {
    final trip = notes.capture('Trip to Rome').id;
    tick();
    final day = notes.capture('Day one').id;
    Relations(store).relate(day, trip, RelationKinds.partOf);
    await edit(tester, day);
    expect(key('parts'), findsNothing);
    await revealInEditor(tester, key('relations'));
    expect(find.text('Related'), findsOneWidget);
    expect(find.text('Part of: Trip to Rome'), findsOneWidget);
    expect(find.byType(RelationsPart), findsOneWidget);
  });
}
