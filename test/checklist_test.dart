import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/app_lock.dart';
import 'package:oldbrainfix/src/conflicts_screen.dart';
import 'package:oldbrainfix/src/line_editing.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/sent_item_screen.dart';
import 'package:oldbrainfix/src/setting_badges.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'card_menu.dart';
import 'editor_actions.dart';
import 'held_ticks.dart';
import 'reveal.dart';
import 'open_settings.dart';

Map<String, Object?> wire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

/// A Note whose Lines are checked off (#120): made from the card's ⋮ and
/// the editor, checked on full cards, counted on compact ones, edited in
/// the editor, within the roles of a Shared Area, picked on the
/// Conflicts screen and shown in a Sent Item's preview.
void main() {
  late Store store;
  late Notes notes;
  late Checklists lists;
  var now = DateTime.utc(2026, 10, 24, 8);

  setUp(() {
    now = DateTime.utc(2026, 10, 24, 8);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    lists = Checklists(store);
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) await reveal(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Starts the app on [on] and opens every Note's card from the browser.
  Future<void> startAtNotes(WidgetTester tester, [Store? on]) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: on ?? store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
  }

  Future<void> cardMenu(WidgetTester tester) => tap(tester, key('note-menu'));

  String idOf(String note, String text, [Store? on]) =>
      Checklists(on ?? store)
          .byNote(note)!
          .lines
          .firstWhere((l) => l.text == text)
          .id;

  /// The Lines of [note] as `text`, `  text` for one of a group, `[x]`
  /// for one shown checked.
  List<String> shown(String note, [Store? on]) => [
    for (final l in Checklists(on ?? store).byNote(note)?.lines ?? <Line>[])
      '${l.inGroup ? '  ' : ''}${l.checked ? '[x] ' : ''}${l.text}',
  ];

  /// Whether the Line [lineId] is struck through, as a text or, in the
  /// editor, as its field.
  bool struck(WidgetTester tester, String lineId) {
    final typed = find.descendant(
      of: key('checklist-field-$lineId'),
      matching: find.byType(TextField),
    );
    final style = typed.evaluate().isEmpty
        ? tester.widget<Text>(key('checklist-line-$lineId')).style
        : tester.widget<TextField>(typed).style;
    return style?.decoration?.contains(TextDecoration.lineThrough) ?? false;
  }

  bool? checkbox(WidgetTester tester, String lineId) =>
      tester.widget<Checkbox>(key('checklist-check-$lineId')).value;

  /// The field the Line [id] is typed in, `new-1` for the first new one.
  Finder field(String id) => find.descendant(
    of: key('checklist-field-$id'),
    matching: find.byType(TextField),
  );

  /// What the field of [id] holds, without the mark at its start.
  String typedIn(WidgetTester tester, String id) => tester
      .widget<TextField>(field(id))
      .controller!
      .text
      .replaceAll(lineStart, '');

  /// Types into the field of [id] as the phone's keyboard does: the
  /// whole value, the cursor at [cursor] of the text.
  Future<void> type(
    WidgetTester tester,
    String id,
    String text,
    int cursor,
  ) async {
    await tester.ensureVisible(field(id));
    await tester.showKeyboard(field(id));
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '$lineStart$text',
        selection: TextSelection.collapsed(offset: cursor + 1),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A Backspace at the start of the Line [id]: the keyboard takes the
  /// mark before the cursor.
  Future<void> backspaceAtStart(WidgetTester tester, String id) async {
    final text = typedIn(tester, id);
    await type(tester, id, text, 0);
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: text,
        selection: const TextSelection.collapsed(offset: 0),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The cursor's field and where the cursor is in its text.
  (String, int)? cursor(WidgetTester tester) {
    for (final element
        in find
            .descendant(of: key('checklist'), matching: find.byType(TextField))
            .evaluate()) {
      final widget = element.widget as TextField;
      if (!(widget.focusNode?.hasFocus ?? false)) continue;
      final controller = widget.controller!;
      return (
        controller.text.replaceAll(lineStart, ''),
        controller.selection.baseOffset - 1,
      );
    }
    return null;
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  group('on the card', () {
    testWidgets('"Make it a Checklist" in the ⋮ makes its lines Lines, an '
        'indented one under the line above, the group in a frame with '
        'its parent; without a heading on top it has no name and its card '
        'says "Checklist" (#309)', (tester) async {
      final note = notes.capture('Trip\nBath\n  Soap\nTent').id;
      await startAtNotes(tester);
      await cardMenu(tester);
      await openCardGroup(tester, 'note-to-plain');
      expect(key('note-to-plain'), findsNothing);
      await tap(tester, key('note-make-checklist'));

      expect(notes.byId(note)!.text, '');
      expect(shown(note), ['Trip', 'Bath', '  Soap', 'Tent']);
      expect(
        find.descendant(of: key('card-name'), matching: find.text('Checklist')),
        findsOneWidget,
      );
      expect(notes.unsorted(), isEmpty);
      final bath = idOf(note, 'Bath');
      final soap = idOf(note, 'Soap');
      final tent = idOf(note, 'Tent');
      for (final id in [bath, soap, tent]) {
        expect(key('checklist-check-$id'), findsOneWidget);
      }
      // The frame holds the group's own Line too (#184), not Tent.
      final frame = key('checklist-group-$bath');
      for (final id in [bath, soap]) {
        expect(
          find.descendant(of: frame, matching: key('checklist-line-$id')),
          findsOneWidget,
        );
        expect(
          tester
              .getRect(frame)
              .contains(tester.getCenter(key('checklist-check-$id'))),
          isTrue,
        );
      }
      expect(
        find.descendant(of: frame, matching: key('checklist-line-$tent')),
        findsNothing,
      );
      expect(
        tester.getTopLeft(key('checklist-check-$soap')).dx,
        greaterThan(tester.getTopLeft(key('checklist-check-$bath')).dx),
      );

      // A Checklist is no Tally, and is made only once.
      await cardMenu(tester);
      await openCardGroup(tester, 'note-make-checklist');
      expect(key('note-make-checklist'), findsNothing);
      expect(key('note-make-tally'), findsNothing);
      expect(key('note-to-plain'), findsOneWidget);
    });

    testWidgets('a full card checks its Lines in place, struck through; the '
        'last of a group checks its parent', (tester) async {
      final note = notes.capture('Trip\nBath\n  Soap\nTent').id;
      lists.make(note);
      final bath = idOf(note, 'Bath');
      final soap = idOf(note, 'Soap');
      final tent = idOf(note, 'Tent');
      await startAtNotes(tester);
      final before = tester.getTopLeft(key('checklist-line-$tent')).dy;

      await tap(tester, key('checklist-check-$soap'));
      expect(shown(note), ['[x] Bath', '  [x] Soap', 'Tent']);
      expect(checkbox(tester, bath), isTrue);
      expect(struck(tester, soap), isTrue);
      expect(struck(tester, bath), isTrue);
      expect(struck(tester, tent), isFalse);
      // It stays where it is.
      expect(tester.getTopLeft(key('checklist-line-$tent')).dy, before);
      expect(notes.byId(note)!.text, 'Trip');

      await tap(tester, key('checklist-check-$bath'));
      expect(shown(note), ['Bath', '  Soap', 'Tent']);
      expect(checkbox(tester, soap), isFalse);
    });

    testWidgets('a Line ticks and strikes in the frame after the tap, and is '
        'saved after it (#338); a box tapped while one waits is saved too, '
        'and two quick taps end as the second left it', (tester) async {
      final note = notes.capture('Trip\nBath\nTent').id;
      lists.make(note);
      final bath = idOf(note, 'Bath');
      final tent = idOf(note, 'Tent');
      await startAtNotes(tester);
      final ticks = HeldTicks();

      await tester.tap(key('checklist-check-$bath'));
      await tester.pump();
      expect(checkbox(tester, bath), isTrue);
      expect(struck(tester, bath), isTrue);
      // Nothing is saved before that frame.
      expect(shown(note), ['Bath', 'Tent']);

      await tester.tap(key('checklist-check-$tent'));
      await tester.pump();
      await tester.tap(key('checklist-check-$bath'));
      await tester.pump();
      expect(checkbox(tester, bath), isFalse);
      expect(struck(tester, bath), isFalse);
      expect(checkbox(tester, tent), isTrue);
      expect(shown(note), ['Bath', 'Tent']);

      await ticks.release(tester);
      expect(shown(note), ['Bath', '[x] Tent']);
      expect(checkbox(tester, bath), isFalse);
      expect(checkbox(tester, tent), isTrue);
      expect(struck(tester, tent), isTrue);
    });

    testWidgets('a tick whose save fails shows the Line as stored again and '
        'says so at the top, with the cause and the fix (#338)', (
      tester,
    ) async {
      final note = notes.capture('Trip\nBath\nTent').id;
      lists.make(note);
      final bath = idOf(note, 'Bath');
      await startAtNotes(tester);
      final ticks = HeldTicks()..failWith(Exception('disk full'));

      await tester.tap(key('checklist-check-$bath'));
      await tester.pump();
      expect(checkbox(tester, bath), isTrue);
      await ticks.release(tester);
      expect(checkbox(tester, bath), isFalse);
      expect(struck(tester, bath), isFalse);
      expect(shown(note), ['Bath', 'Tent']);
      await tap(tester, find.text('A tick could not be saved.'));
      expect(find.text('Tick not saved'), findsOneWidget);
      expect(
        find.text(
          'This Device could not write to its storage. '
          'Free some storage, then tick again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a compact card shows how many are open (#189); "Uncheck all" '
        'in the ⋮ unchecks them', (tester) async {
      final note = notes.capture('Shop\n✓ Milk\nEggs\n✓ Tea').id;
      lists.make(note);
      await startAtNotes(tester);
      await tap(tester, key('compactNotes'));
      expect(find.text('1 of 3 open'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);

      await cardMenu(tester);
      await openCardGroup(tester, 'note-uncheck-all');
      await tap(tester, key('note-uncheck-all'));
      expect(shown(note), ['Milk', 'Eggs', 'Tea']);
      expect(find.text('3 of 3 open'), findsOneWidget);
      await cardMenu(tester);
      await openCardGroup(tester, 'note-uncheck-all');
      // Nothing left to uncheck.
      expect(key('note-uncheck-all'), findsNothing);
    });

    testWidgets('a compact card of a list without a name says "Checklist" '
        'over its count (#309)', (tester) async {
      final note = notes.capture('Milk\nEggs').id;
      lists.makeFromText(note);
      await startAtNotes(tester);
      await tap(tester, key('compactNotes'));
      expect(
        find.descendant(
          of: key('card-name'),
          matching: find.text('Checklist'),
          matchRoot: true,
        ),
        findsOneWidget,
      );
      expect(find.text('2 of 2 open'), findsOneWidget);
      expect(notes.byId(note)!.text, '');
    });

    testWidgets('"Back to a plain Note" in the ⋮ writes every Line into the '
        'text, checked ones marked, group Lines indented', (tester) async {
      final note = notes.capture('Trip\nBath\n  Soap\n✓ Tent').id;
      lists.make(note);
      await startAtNotes(tester);
      await cardMenu(tester);
      await openCardGroup(tester, 'note-to-plain');
      await tap(tester, key('note-to-plain'));
      expect(lists.isChecklist(note), isFalse);
      expect(notes.byId(note)!.text, 'Trip\nBath\n  Soap\n✓ Tent');
      expect(find.byType(Checkbox), findsNothing);
      await cardMenu(tester);
      await openCardGroup(tester, 'note-make-checklist');
      expect(key('note-make-checklist'), findsOneWidget);
    });
  });

  group('in the editor', () {
    Future<void> openEditor(WidgetTester tester, String text) async {
      await startAtNotes(tester);
      await tester.longPress(find.text(text).first);
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsOneWidget);
    }

    /// Makes the Note the kind [kind] through its kind badge (#188).
    Future<void> pickKind(WidgetTester tester, NoteKind kind) async {
      await tester.ensureVisible(key('badge-kind'));
      await tester.pumpAndSettle();
      await tap(tester, key('badge-kind'));
      await tap(tester, key('kind-${kind.name}'));
    }

    Future<void> lineMenu(WidgetTester tester, String id) =>
        tap(tester, key('checklist-menu-$id'));

    testWidgets('Checklist in the kind badge makes the text as typed one; '
        'the name keeps the title, also after leaving', (tester) async {
      final note = notes.capture('Shop').id;
      await openEditor(tester, 'Shop');
      // Under a heading, which stays its name (#309).
      await tester.enterText(
        find.byType(TextField).first,
        '# Shop\nMilk\nEggs',
      );
      await pickKind(tester, NoteKind.checklist);
      expect(shown(note), ['Milk', 'Eggs']);
      expect(key('checklist'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Shop',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(note)!.text, 'Shop');
      expect(shown(note), ['Milk', 'Eggs']);
    });

    testWidgets('Checklist in the kind badge makes typed lines without a '
        'heading every one a Line, the name left empty, also after leaving '
        '(#309)', (tester) async {
      final note = notes.capture('Milk').id;
      await openEditor(tester, 'Milk');
      await tester.enterText(find.byType(TextField).first, 'Milk\nEggs');
      await pickKind(tester, NoteKind.checklist);
      expect(shown(note), ['Milk', 'Eggs']);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(note)!.text, '');
      expect(shown(note), ['Milk', 'Eggs']);
    });

    testWidgets('Lines are typed in place: Return splits a Line or starts an '
        'empty one, Backspace at the start joins, and leaving keeps what '
        'was typed', (tester) async {
      final note = notes.capture('Shop\nMilk\nEggs').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      // One block of text: no field to add from, no "Add Line" (#184).
      expect(key('checklist-add-text'), findsNothing);
      expect(key('checklist-add'), findsNothing);
      final milk = idOf(note, 'Milk');
      final eggs = idOf(note, 'Eggs');
      expect(typedIn(tester, milk), 'Milk');

      // "Milk|Bread", Return: "Milk" and a new Line "Bread" under it.
      await type(tester, milk, 'MilkBread', 4);
      await type(tester, milk, 'Milk\nBread', 5);
      expect(shown(note), ['Milk', 'Bread', 'Eggs']);
      final bread = idOf(note, 'Bread');
      expect(cursor(tester), ('Bread', 0));

      // Return at the end: an empty Line with an open box, stored once
      // it holds text, at the latest on leaving.
      await type(tester, eggs, 'Eggs\n', 5);
      expect(shown(note), ['Milk', 'Bread', 'Eggs']);
      expect(cursor(tester), ('', 0));
      expect(
        tester.widget<Checkbox>(key('checklist-check-new-1')).value,
        isFalse,
      );
      await type(tester, 'new-1', 'Tea', 3);
      expect(shown(note), ['Milk', 'Bread', 'Eggs']);

      // Backspace at the start: the text goes to the end of the Line
      // above, which keeps its state; the joined Line's check stays in
      // the log.
      lists.check(bread);
      await tester.pumpAndSettle();
      await backspaceAtStart(tester, bread);
      expect(shown(note), ['MilkBread', 'Eggs', 'Tea']);
      expect(cursor(tester), ('MilkBread', 4));
      expect(store.current(bread, ChecklistKeys.checked), isNotNull);
      expect(store.current(bread, ChecklistKeys.trashed), isNotNull);
      // The joined Line is under "Removed Lines" with the text it had,
      // without an announcement: typing is no delete to undo (#268).
      expect(lists.deletedLines(note).map((l) => l.text), ['Bread']);
      expect(key('lines-removed'), findsOneWidget);
      expect(find.text('Line deleted'), findsNothing);

      // An empty Line simply goes, the cursor to the end of the one above.
      await type(tester, idOf(note, 'Tea'), 'Tea\n', 4);
      expect(cursor(tester), ('', 0));
      await backspaceAtStart(tester, 'new-2');
      expect(key('checklist-field-new-2'), findsNothing);
      expect(cursor(tester), ('Tea', 3));

      // Typed and left: kept; an empty Line is dropped.
      await type(tester, idOf(note, 'Tea'), 'Green tea\n', 10);
      expect(cursor(tester), ('', 0));
      await leave(tester);
      expect(shown(note), ['MilkBread', 'Eggs', 'Green tea']);
      expect(lists.byNote(note)!.lines.first.checked, isFalse);
    });

    testWidgets('lines pasted into a Line become a Line each, without '
        'their list marks, and "[x]" checks one (obf-1369)', (tester) async {
      final note = notes.capture('Shop\nMilk\nEggs').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      final eggs = idOf(note, 'Eggs');
      const pasted = '\n- Bread\n[x] Tea\n\n• Jam';
      await type(tester, eggs, 'Eggs$pasted', 4 + pasted.length);
      expect(shown(note), ['Milk', 'Eggs', 'Bread', '[x] Tea', 'Jam']);
      expect(cursor(tester), ('Jam', 3));
      await leave(tester);
      expect(shown(note), ['Milk', 'Eggs', 'Bread', '[x] Tea', 'Jam']);
    });

    testWidgets('joining a Line with a group keeps the group, under the Line '
        'above now', (tester) async {
      final note = notes.capture('Shop\nMilk\nEggs\n  Soap').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      await backspaceAtStart(tester, idOf(note, 'Eggs'));
      expect(shown(note), ['MilkEggs', '  Soap']);
    });

    testWidgets('a new list starts with one empty Line, the cursor in it; '
        'Return makes the next, and the only Line stays', (tester) async {
      // A heading alone stays its name (#309).
      final note = notes.capture('Trip:').id;
      await openEditor(tester, 'Trip:');
      await pickKind(tester, NoteKind.checklist);
      expect(shown(note), isEmpty);
      expect(key('checklist-field-new-1'), findsOneWidget);
      expect(cursor(tester), ('', 0));
      expect(
        tester.widget<Checkbox>(key('checklist-check-new-1')).value,
        false,
      );

      // A Backspace in the only Line leaves it there to type in.
      await backspaceAtStart(tester, 'new-1');
      expect(key('checklist-field-new-1'), findsOneWidget);

      await type(tester, 'new-1', 'Tent\n', 5);
      await type(tester, 'new-2', 'Soap', 4);
      await leave(tester);
      expect(shown(note), ['Tent', 'Soap']);
    });

    testWidgets('the Line deleted last by ⋮ leaves an empty one to type in', (
      tester,
    ) async {
      final note = notes.capture('Shop\nMilk').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      final milk = idOf(note, 'Milk');
      expect(key('checklist-field-new-1'), findsNothing);
      await lineMenu(tester, milk);
      await tap(tester, key('checklist-delete'));
      expect(shown(note), isEmpty);
      expect(key('checklist-field-new-1'), findsOneWidget);
    });

    testWidgets('the Lines read as one block, and a group\'s frame holds its '
        'own Line', (tester) async {
      final note = notes.capture('Trip\nBath\n  Soap\nTent').id;
      lists.make(note);
      await openEditor(tester, 'Trip');
      final bath = idOf(note, 'Bath');
      final soap = idOf(note, 'Soap');
      final tent = idOf(note, 'Tent');
      final frame = key('checklist-group-$bath');
      for (final id in [bath, soap]) {
        expect(
          tester
              .getRect(frame)
              .contains(tester.getCenter(key('checklist-check-$id'))),
          isTrue,
        );
      }
      expect(
        tester
            .getRect(frame)
            .contains(tester.getCenter(key('checklist-check-$tent'))),
        isFalse,
      );
      // Rows 40 high, the boxes 40 wide: no gaps between the Lines.
      double top(String id) => tester.getTopLeft(key('checklist-check-$id')).dy;
      expect(top(soap) - top(bath), 40);
      expect(tester.getSize(key('checklist-check-$bath')), const Size(40, 40));
    });

    testWidgets('a new Line stored while typed in keeps its field and the '
        'cursor', (tester) async {
      final note = notes.capture('Shop\nMilk').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      await type(tester, idOf(note, 'Milk'), 'Milk\n', 5);
      await type(tester, 'new-1', 'Tea', 3);
      await tester.tap(key('checklist-check-new-1'));
      await tester.pumpAndSettle();
      expect(shown(note), ['Milk', '[x] Tea']);
      expect(key('checklist-field-${idOf(note, 'Tea')}'), findsOneWidget);
      expect(cursor(tester), ('Tea', 3));
    });

    testWidgets('a Line emptied is deleted on leaving; Return at the start '
        'puts an empty Line above', (tester) async {
      final note = notes.capture('Shop\nMilk\nEggs').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      final milk = idOf(note, 'Milk');
      final eggs = idOf(note, 'Eggs');
      await type(tester, eggs, '\nEggs', 1);
      expect(cursor(tester), ('Eggs', 0));
      await type(tester, 'new-1', 'Tea', 3);
      await type(tester, milk, '', 0);
      await leave(tester);
      expect(shown(note), ['Tea', 'Eggs']);
      expect(store.current(milk, ChecklistKeys.trashed), isNotNull);
    });

    testWidgets('"in" and "out" above the keyboard move the Line with the '
        'cursor into a group and out; Return in a group stays in it, and a '
        'Line with a group gets the new one first', (tester) async {
      final note = notes.capture('Shop\nMilk\nEggs').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      final milk = idOf(note, 'Milk');
      final eggs = idOf(note, 'Eggs');
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      addTearDown(tester.view.resetViewInsets);

      await type(tester, milk, 'Milk', 4);
      // The first Line has nothing to go under.
      final indent = tester.widget<GestureDetector>(key('line-indent'));
      expect(indent.onTap, isNull);
      await type(tester, eggs, 'Eggs', 4);
      await tester.tap(key('line-indent'));
      await tester.pumpAndSettle();
      expect(shown(note), ['Milk', '  Eggs']);
      expect(cursor(tester), ('Eggs', 4));

      await type(tester, eggs, 'Eggs\n', 5);
      await type(tester, 'new-1', 'Soap', 4);
      await tester.tap(key('line-outdent'));
      await tester.pumpAndSettle();
      await tester.tap(key('line-indent'));
      await tester.pumpAndSettle();
      await type(tester, milk, 'Mi\nlk', 3);
      expect(shown(note), ['Mi', '  lk', '  Eggs', '  Soap']);

      final lk = idOf(note, 'lk');
      await type(tester, lk, 'lk', 2);
      await tester.tap(key('line-outdent'));
      await tester.pumpAndSettle();
      // "lk" now heads the group below it.
      expect(shown(note), ['Mi', 'lk', '  Eggs', '  Soap']);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('⋮ on a Line moves, indents and deletes it', (tester) async {
      final note = notes.capture('Shop\nMilk\nEggs\nTea\n  Green').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      final milk = idOf(note, 'Milk');
      await lineMenu(tester, milk);
      // The first Line has nothing above to move past or go under; its
      // text is typed in place.
      expect(key('checklist-up'), findsNothing);
      expect(key('checklist-indent'), findsNothing);
      expect(key('checklist-rename'), findsNothing);
      await tap(tester, key('checklist-down'));
      expect(shown(note), ['Eggs', 'Milk', 'Tea', '  Green']);
      await lineMenu(tester, milk);
      await tap(tester, key('checklist-down'));
      // Past the next Line with its group, never into it.
      expect(shown(note), ['Eggs', 'Tea', '  Green', 'Milk']);
      await lineMenu(tester, milk);
      expect(key('checklist-down'), findsNothing);
      await tap(tester, key('checklist-up'));
      expect(shown(note), ['Eggs', 'Milk', 'Tea', '  Green']);

      final eggs = idOf(note, 'Eggs');
      await lineMenu(tester, milk);
      await tap(tester, key('checklist-indent'));
      expect(shown(note), ['Eggs', '  Milk', 'Tea', '  Green']);
      expect(key('checklist-group-$eggs'), findsOneWidget);

      final green = idOf(note, 'Green');
      await lineMenu(tester, green);
      await tap(tester, key('checklist-outdent'));
      expect(shown(note), ['Eggs', '  Milk', 'Tea', 'Green']);

      // What was typed is kept before the menu changes anything.
      await type(tester, green, 'Green tea', 9);
      await lineMenu(tester, green);
      await tap(tester, key('checklist-delete'));
      // It asks nothing: the announcement at the top undoes it (#268).
      expect(find.byType(AlertDialog), findsNothing);
      expect(shown(note), ['Eggs', '  Milk', 'Tea']);
      expect(Checklists(store).byNote(note)!.line(green), isNull);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('a Line deleted by ⋮ comes back from the announcement at '
        'the top, and from the folded "Removed Lines" (#268)', (tester) async {
      final note = notes.capture('Shop\nMilk\nEggs').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      final milk = idOf(note, 'Milk');
      expect(key('lines-removed'), findsNothing);

      await lineMenu(tester, milk);
      await tap(tester, key('checklist-delete'));
      expect(shown(note), ['Eggs']);
      expect(find.text('Line deleted'), findsOneWidget);
      await tap(tester, find.text('Line deleted'));
      expect(shown(note), ['Milk', 'Eggs']);
      expect(key('lines-removed'), findsNothing);

      await lineMenu(tester, milk);
      await tap(tester, key('checklist-delete'));
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Line deleted'), findsNothing);
      expect(shown(note), ['Eggs']);
      // Folded until a tap opens it.
      expect(key('lines-removed'), findsOneWidget);
      expect(key('line-restore-$milk'), findsNothing);
      await tester.ensureVisible(key('lines-removed'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Removed Lines'));
      expect(find.text('Milk'), findsOneWidget);
      await tester.ensureVisible(key('line-restore-$milk'));
      await tester.pumpAndSettle();
      await tap(tester, key('line-restore-$milk'));
      expect(shown(note), ['Milk', 'Eggs']);
      expect(key('lines-removed'), findsNothing);
      expect(store.localSetting('linesRemovedOpen'), 'true');
    });

    testWidgets('a Line just typed has its ⋮ once it holds text, and each '
        'entry stores it first (#202)', (tester) async {
      final note = notes.capture('Shop\nMilk\nEggs').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      final eggs = idOf(note, 'Eggs');

      // An empty new Line has nothing to act on.
      await type(tester, eggs, 'Eggs\n', 5);
      expect(key('checklist-menu-new-1'), findsNothing);
      await type(tester, 'new-1', 'Tea', 3);
      expect(shown(note), ['Milk', 'Eggs']);
      expect(key('checklist-menu-new-1'), findsOneWidget);
      await lineMenu(tester, 'new-1');
      await tap(tester, key('checklist-up'));
      expect(shown(note), ['Milk', 'Tea', 'Eggs']);

      await type(tester, eggs, 'Eggs\n', 5);
      await type(tester, 'new-2', 'Soap', 4);
      await lineMenu(tester, 'new-2');
      await tap(tester, key('checklist-indent'));
      expect(shown(note), ['Milk', 'Tea', 'Eggs', '  Soap']);

      await type(tester, idOf(note, 'Soap'), 'Soap\n', 5);
      await type(tester, 'new-3', 'Salt', 4);
      await lineMenu(tester, 'new-3');
      await tap(tester, key('checklist-delete'));
      expect(shown(note), ['Milk', 'Tea', 'Eggs', '  Soap']);
      expect(key('checklist-field-new-3'), findsNothing);
    });

    testWidgets('a Line ticks and strikes in the frame after the tap, and is '
        'saved after it (#338)', (tester) async {
      final note = notes.capture('Shop\nMilk\nEggs').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      final milk = idOf(note, 'Milk');
      final ticks = HeldTicks();

      await tester.tap(key('checklist-check-$milk'));
      await tester.pump();
      expect(checkbox(tester, milk), isTrue);
      expect(struck(tester, milk), isTrue);
      expect(shown(note), ['Milk', 'Eggs']);

      await ticks.release(tester);
      expect(shown(note), ['[x] Milk', 'Eggs']);
      expect(checkbox(tester, milk), isTrue);
      expect(struck(tester, milk), isTrue);

      // A save that fails shows it as stored again and says so.
      final eggs = idOf(note, 'Eggs');
      ticks.failWith(Exception('disk full'));
      await tester.tap(key('checklist-check-$eggs'));
      await tester.pump();
      expect(checkbox(tester, eggs), isTrue);
      await ticks.release(tester);
      expect(checkbox(tester, eggs), isFalse);
      expect(struck(tester, eggs), isFalse);
      expect(shown(note), ['[x] Milk', 'Eggs']);
      expect(find.text('A tick could not be saved.'), findsOneWidget);
    });

    testWidgets('checks and "Uncheck all" there too, "Back to a plain Note" '
        'in its kind badge; the field then holds the whole text', (
      tester,
    ) async {
      final note = notes.capture('Shop\nMilk\nEggs').id;
      lists.make(note);
      await openEditor(tester, 'Shop');
      final milk = idOf(note, 'Milk');
      expect(key('checklist-uncheck-all'), findsNothing);
      await tap(tester, key('checklist-check-$milk'));
      expect(shown(note), ['[x] Milk', 'Eggs']);
      expect(struck(tester, milk), isTrue);
      await tap(tester, key('checklist-uncheck-all'));
      expect(shown(note), ['Milk', 'Eggs']);

      await tap(tester, key('checklist-check-$milk'));
      await pickKind(tester, NoteKind.plain);
      expect(lists.isChecklist(note), isFalse);
      expect(key('checklist'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Shop\n✓ Milk\nEggs',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(notes.byId(note)!.text, 'Shop\n✓ Milk\nEggs');
    });
  });

  group('in a Shared Area', () {
    late Store ben;
    late String note;

    setUp(() {
      store
        ..applyProfileDefaults(name: 'Desk')
        ..renameOwnProfile('Ann');
      ben = Store.inMemory()
        ..starterSetOffered = true
        ..alarmSetupDone = true
        ..applyProfileDefaults(name: 'Pixel')
        ..renameOwnProfile('Ben');
      // Every group of the editor's bar open, as left (obf-1239).
      openEditorGroups(ben);
      final house = Places(store).addArea('Household');
      note = notes.capture('Shop\nMilk\nEggs', place: house.id).id;
      lists.make(note);
      final area = store.share(house.id);
      // Ann's computer invites Ben's phone as a Member.
      final done = answerSync(
        store,
        wire(
          syncRequest(
            ben,
            store.versionVector(),
            name: 'Phone',
            hostDevice: store.deviceId,
            invited: true,
          ),
        ),
        name: 'Desk',
        inviting: Invite(area, role: AreaRole.member),
      )!;
      applyAnswer(ben, wire(done.answer), shared: true);
    });
    tearDown(() => ben.close());

    testWidgets('a Member checks and adds Lines; renaming, deleting, moving '
        'and the kind stay with the author', (tester) async {
      expect(shown(note, ben), ['Milk', 'Eggs']);
      final milk = idOf(note, 'Milk', ben);
      await startAtNotes(tester, ben);
      await cardMenu(tester);
      await openCardGroup(tester, 'note-to-plain');
      expect(key('note-to-plain'), findsNothing);
      expect(key('note-make-checklist'), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      await tap(tester, key('checklist-check-$milk'));
      expect(shown(note, ben), ['[x] Milk', 'Eggs']);
      await cardMenu(tester);
      await openCardGroup(tester, 'note-uncheck-all');
      expect(key('note-uncheck-all'), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Shop'));
      await tester.pumpAndSettle();
      expect(key('checklist-menu-$milk'), findsNothing);
      expect(
        tester.widget<SettingBadge>(key('badge-kind')).onTap,
        isNull,
        reason: 'the kind stays with the author',
      );
      // Ann's Lines are no fields of his.
      expect(key('checklist-field-$milk'), findsNothing);
      expect(key('checklist-line-$milk'), findsOneWidget);

      // Under Ann's Lines an empty one of his own to type in.
      await type(tester, 'new-1', 'Bread', 5);
      // A Backspace at its start does not join it with Ann's Line.
      await backspaceAtStart(tester, 'new-1');
      expect(typedIn(tester, 'new-1'), 'Bread');
      await leave(tester);
      expect(shown(note, ben), ['[x] Milk', 'Eggs', 'Bread']);

      // His own Line is his to change.
      await tester.longPress(find.text('Shop'));
      await tester.pumpAndSettle();
      final bread = idOf(note, 'Bread', ben);
      expect(key('checklist-field-$bread'), findsOneWidget);
      await tap(tester, key('checklist-menu-$bread'));
      expect(key('checklist-up'), findsOneWidget);
      expect(key('checklist-delete'), findsOneWidget);
    });

    testWidgets('a tap under the Lines takes a Member into the empty Line '
        'under the author\'s, then to the end of his own last Line '
        '(obf-1374)', (tester) async {
      await startAtNotes(tester, ben);
      await tester.longPress(find.text('Shop'));
      await tester.pumpAndSettle();
      expect(cursor(tester), isNull, reason: 'opened without a cursor');
      await tap(tester, key('checklist-below-lines'));
      expect(cursor(tester), ('', 0));
      expect(tester.testTextInput.isVisible, isTrue);
      await type(tester, 'new-1', 'Bread', 5);
      await leave(tester);
      expect(shown(note, ben), ['Milk', 'Eggs', 'Bread']);

      await tester.longPress(find.text('Shop'));
      await tester.pumpAndSettle();
      expect(cursor(tester), isNull);
      await tap(tester, key('checklist-below-lines'));
      expect(cursor(tester), ('Bread', 5));
      expect(key('checklist-field-new-1'), findsNothing, reason: 'no new row');
    });
  });

  group('elsewhere', () {
    Widget screen(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

    testWidgets('two renames of one Line apart are a Conflict on the '
        'Conflicts screen, under the Note it belongs to', (tester) async {
      final desk = Store.inMemory(clock: () => now);
      addTearDown(desk.close);
      final note = notes.capture('Shop\nMilk').id;
      lists.make(note);
      desk.applyEntries(
        store.entriesSince(const {}),
        keys: [store.ownKeyRecord],
      );
      final milk = idOf(note, 'Milk');
      lists.rename(milk, 'Oat milk');
      Checklists(desk).rename(milk, 'Soy milk');
      store.applyEntries(
        desk.entriesSince(const {}),
        keys: [desk.ownKeyRecord],
      );
      expect(store.conflicts(), hasLength(1));

      await tester.pumpWidget(screen(ConflictsScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('Line of a Checklist'), findsOneWidget);
      expect(find.text('Shop'), findsOneWidget);
      expect(find.text('Oat milk'), findsOneWidget);
      expect(find.text('Soy milk'), findsOneWidget);
      await tester.tap(find.text('Soy milk'));
      await tester.pumpAndSettle();
      expect(find.text('No conflicts. Every Device agrees.'), findsOneWidget);
      expect(shown(note), ['Soy milk']);
    });

    testWidgets('a Line Conflict of a closed locked Area stays out', (
      tester,
    ) async {
      final desk = Store.inMemory(clock: () => now);
      addTearDown(desk.close);
      final area = Places(store).addArea('Doctor');
      final note = notes.capture('Ask\nBlood test', place: area.id).id;
      lists.make(note);
      desk.applyEntries(
        store.entriesSince(const {}),
        keys: [store.ownKeyRecord],
      );
      final line = idOf(note, 'Blood test');
      lists.rename(line, 'Blood test on Monday');
      Checklists(desk).rename(line, 'Blood test on Tuesday');
      store.applyEntries(
        desk.entriesSince(const {}),
        keys: [desk.ownKeyRecord],
      );
      expect(store.conflicts(), hasLength(1));
      store.setPin('1234', iterations: 1);
      store.setAreaLocked(area.id, true);
      final lock = AppLock(store: store);
      addTearDown(lock.dispose);

      Future<void> show(Key key) async {
        await tester.pumpWidget(
          screen(
            LockScope(
              lock: lock,
              child: ConflictsScreen(key: key, store: store),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(const ValueKey('closed'));
      expect(find.text('Line of a Checklist'), findsNothing);
      lock.openArea(area.id);
      await show(const ValueKey('open'));
      expect(find.text('Line of a Checklist'), findsOneWidget);
    });

    testWidgets('a Sent Item shows its Lines, and an update what it does '
        'to them', (tester) async {
      final ann = Store.inMemory(clock: () => now)
        ..applyProfileDefaults(name: 'Ann');
      addTearDown(ann.close);
      final note = Notes(ann).capture('Trip\nBath\n  Soap\n✓ Tent').id;
      Checklists(ann).make(note);
      final first = openSentItem(store, sendNote(ann, note));
      await tester.pumpWidget(
        screen(SentItemScreen(store: store, opened: first)),
      );
      await tester.pumpAndSettle();
      expect(key('sent-lines'), findsOneWidget);
      for (final text in ['Bath', 'Soap', 'Tent']) {
        expect(
          find.descendant(of: key('sent-lines'), matching: find.text(text)),
          findsOneWidget,
        );
      }
      final checks = tester
          .widgetList<Checkbox>(
            find.descendant(
              of: key('sent-lines'),
              matching: find.byType(Checkbox),
            ),
          )
          .toList();
      expect([for (final c in checks) c.value], [false, false, true]);
      // To look at, not to check.
      expect(checks.every((c) => c.onChanged == null), isTrue);
      final bath = first.item.lines!.first.id;
      expect(key('checklist-group-$bath'), findsOneWidget);

      acceptSentItem(store, first.item);
      final lines = Checklists(ann);
      lines.rename(idOf(note, 'Bath', ann), 'Shower');
      lines.delete(idOf(note, 'Tent', ann));
      lines.add(note, 'Torch');
      final update = openSentItem(store, sendNote(ann, note));
      await tester.pumpWidget(
        screen(
          SentItemScreen(
            key: const ValueKey('update'),
            store: store,
            opened: update,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('New Line: Torch'), findsOneWidget);
      expect(find.text('Line: Bath → Shower'), findsOneWidget);
      expect(find.text('Line removed: Tent'), findsOneWidget);
    });
  });
}
