import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/merge_into_screen.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'reveal.dart';
import 'open_settings.dart';

/// obf-1236 on the phone: Merge into… offers only what may merge by Kind,
/// a Section's own Text format button, and Split to own Note.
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

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Starts the app and opens every Note's card from the browser.
  Future<void> startAtNotes(WidgetTester tester) async {
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
  }

  Finder card(String text) => find.ancestor(
    of: find.textContaining(text, findRichText: true).first,
    matching: find.byType(NoteCard),
  );

  Finder mergeOn(String text) =>
      find.descendant(of: card(text), matching: find.byTooltip('Merge into…'));

  /// The texts of the cards the picker offers.
  List<String> offered() => [
    for (final element
        in find
            .descendant(
              of: find.byType(MergeIntoScreen),
              matching: find.byType(NoteCard),
            )
            .evaluate())
      (element.widget as NoteCard).note.text,
  ];

  /// Opens the editor of the Note whose card shows [text].
  Future<void> openEditor(WidgetTester tester, String text) async {
    await tester.longPress(find.textContaining(text, findRichText: true).first);
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// Marks [part] of the text in the field [field] and shows the toolbar
  /// above it.
  Future<void> mark(WidgetTester tester, Finder field, String part) async {
    final editable = find.descendant(
      of: field,
      matching: find.byType(EditableText),
    );
    await reveal(tester, editable);
    await tester.showKeyboard(editable);
    final state = tester.state<EditableTextState>(editable);
    final text = state.textEditingValue.text;
    final start = text.indexOf(part);
    state.userUpdateTextEditingValue(
      state.textEditingValue.copyWith(
        selection: TextSelection(
          baseOffset: start,
          extentOffset: start + part.length,
        ),
      ),
      SelectionChangedCause.longPress,
    );
    await tester.pump();
    state.showToolbar();
    await tester.pumpAndSettle();
  }

  testWidgets('Merge into… offers only the Notes the Note may merge into, '
      'and a Tally has none', (tester) async {
    notes.capture('sauce');
    tick();
    final steps = notes.capture('Steps').id;
    Tallies(store).addField(steps, name: 'Steps', unit: 'steps');
    tick();
    Checklists(store).make(notes.capture('Packing').id);
    tick();
    notes.capture('more sauce');
    await startAtNotes(tester);

    expect(mergeOn('Steps'), findsNothing);
    await tap(tester, mergeOn('more sauce'));
    // A Plain Note goes into a list as Lines too (obf-1350).
    expect(offered(), unorderedEquals(['sauce', 'Packing']));
  });

  testWidgets('several ticked Notes are offered only what each may merge '
      'into; a Tally ticked greys Merge into…', (tester) async {
    notes.capture('sauce');
    tick();
    Checklists(store).make(notes.capture('Packing').id);
    tick();
    final steps = notes.capture('Steps').id;
    Tallies(store).addField(steps, name: 'Steps', unit: 'steps');
    tick();
    final more = notes.capture('more sauce').id;
    tick();
    final salt = notes.capture('salt').id;
    await startAtNotes(tester);

    await tap(tester, find.byKey(const ValueKey('selectNotes')));
    await tap(tester, find.byKey(ValueKey('select-$more')));
    await tap(tester, find.byKey(ValueKey('select-$salt')));
    await tap(tester, find.byKey(const ValueKey('selection-merge')));
    expect(
      offered(),
      unorderedEquals(['salt', 'more sauce', 'sauce', 'Packing']),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, find.byKey(ValueKey('select-$steps')));
    final merge = tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(const ValueKey('selection-merge')),
        matching: find.byType(IconButton),
      ),
    );
    expect(merge.onPressed, isNull);
  });

  testWidgets('a Section\'s own Text format button makes only that Section '
      'code, one step for Undo', (tester) async {
    final note = notes.capture('Backup notes');
    final section = notes.amend(note.id, 'rsync -a home backup');
    await startAtNotes(tester);
    await openEditor(tester, 'Backup notes');

    final button = find.byKey(ValueKey('section-format:${section.id}'));
    await reveal(tester, button);
    await tap(tester, button);
    await tap(tester, find.byKey(const ValueKey('format-code')));
    expect(notes.section(section.id)?.textFormat, TextFormats.code);
    expect(notes.byId(note.id)?.textFormat, TextFormats.plain);
    await tap(tester, find.byKey(const ValueKey('editor-undo')));
    expect(notes.section(section.id)?.textFormat, TextFormats.plain);
    await tap(tester, find.byKey(const ValueKey('editor-redo')));
    expect(notes.section(section.id)?.textFormat, TextFormats.code);

    // Typed marks stay words in a Code text.
    final field = find.byKey(ValueKey('section-text:${section.id}'));
    await tester.enterText(
      find.descendant(of: field, matching: find.byType(EditableText)),
      'rsync -a **home** backup',
    );
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(notes.section(section.id)?.textFormat, TextFormats.code);
    expect(notes.section(section.id)?.text, 'rsync -a **home** backup');
  });

  testWidgets('Split to own Note makes the marked lines a Note of their own; '
      'Undo puts them back and the new Note in the trash', (tester) async {
    final note = notes.capture('Groceries\nmilk\neggs\nCall the plumber');
    await startAtNotes(tester);
    await openEditor(tester, 'Groceries');

    await mark(tester, find.byKey(const ValueKey('note-text')), 'milk\neggs');
    await tap(tester, find.text('Split to own Note'));
    expect(notes.byId(note.id)?.text, 'Groceries\nCall the plumber');
    final made = notes
        .all()
        .where((n) => n.id != note.id && n.text == 'milk\neggs')
        .single;
    expect(find.text('Moved to its own Note'), findsOneWidget);
    expect(find.byKey(const ValueKey('announcement-also')), findsOneWidget);

    await tap(tester, find.byKey(const ValueKey('announcement-undo')));
    expect(
      notes.byId(note.id)?.text,
      'Groceries\nmilk\neggs\nCall the plumber',
    );
    expect(notes.byId(made.id)?.isTrashed, isTrue);

    // Leaving the editor writes nothing over it.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      notes.byId(note.id)?.text,
      'Groceries\nmilk\neggs\nCall the plumber',
    );
  });

  testWidgets('the offer still undoes, and opens, once the editor is '
      'left', (tester) async {
    final note = notes.capture('Groceries\nmilk\nCall the plumber');
    await startAtNotes(tester);
    await openEditor(tester, 'Groceries');
    await mark(tester, find.byKey(const ValueKey('note-text')), 'milk');
    await tap(tester, find.text('Split to own Note'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsNothing);
    await tap(tester, find.byKey(const ValueKey('announcement-undo')));
    expect(notes.byId(note.id)?.text, 'Groceries\nmilk\nCall the plumber');
    expect(notes.all().where((n) => n.text == 'milk' && !n.isTrashed), isEmpty);

    await openEditor(tester, 'Groceries');
    await mark(tester, find.byKey(const ValueKey('note-text')), 'milk');
    await tap(tester, find.text('Split to own Note'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('announcement-also')));
    final open = tester.widget<NoteEditorScreen>(find.byType(NoteEditorScreen));
    expect(notes.byId(open.noteId)?.text, 'milk');
  });

  testWidgets('Open in the offer opens the new Note; the whole text is not '
      'offered to split', (tester) async {
    final note = notes.capture('Groceries\nmilk');
    await startAtNotes(tester);
    await openEditor(tester, 'Groceries');

    await mark(
      tester,
      find.byKey(const ValueKey('note-text')),
      'Groceries\nmilk',
    );
    expect(find.text('Split to own Note'), findsNothing);
    await mark(tester, find.byKey(const ValueKey('note-text')), 'milk');
    await tap(tester, find.text('Split to own Note'));
    expect(notes.byId(note.id)?.text, 'Groceries');

    await tap(tester, find.byKey(const ValueKey('announcement-also')));
    // The new Note's editor over the Note's.
    expect(
      find.byType(NoteEditorScreen, skipOffstage: false),
      findsNWidgets(2),
    );
    final top = tester.widget<NoteEditorScreen>(find.byType(NoteEditorScreen));
    expect(notes.byId(top.noteId)?.text, 'milk');
  });

  testWidgets('a Section\'s text splits too', (tester) async {
    final note = notes.capture('Trip');
    final section = notes.amend(note.id, 'Tickets\nPassport');
    await startAtNotes(tester);
    await openEditor(tester, 'Trip');

    await mark(
      tester,
      find.byKey(ValueKey('section-text:${section.id}')),
      'Passport',
    );
    await tap(tester, find.text('Split to own Note'));
    expect(notes.section(section.id)?.text, 'Tickets');
    expect(notes.all().where((n) => n.text == 'Passport'), hasLength(1));

    // The editor's Undo takes it back as one step, its Redo again.
    final made = notes.all().singleWhere((n) => n.text == 'Passport');
    await tap(tester, find.byKey(const ValueKey('editor-undo')));
    expect(notes.section(section.id)?.text, 'Tickets\nPassport');
    expect(notes.byId(made.id)?.isTrashed, isTrue);
    await tap(tester, find.byKey(const ValueKey('editor-redo')));
    expect(notes.section(section.id)?.text, 'Tickets');
    expect(notes.byId(made.id)?.isTrashed, isFalse);
  });

  for (final (locale, label) in [
    (const Locale('en'), 'Split to own Note'),
    (const Locale('de'), 'In eigene Notiz auslagern'),
  ]) {
    testWidgets('Split to own Note comes right after Copy, before what a '
        'narrow phone puts behind ⋮ ($locale)', (tester) async {
      // 360 points wide.
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = [locale];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      // Something to paste: Paste shows too.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => switch (call.method) {
          'Clipboard.hasStrings' => {'value': true},
          'Clipboard.getData' => {'text': 'tea'},
          _ => null,
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      notes.capture('Groceries\nmilk\neggs');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await swipeToAreas(tester);
      await tap(
        tester,
        find.byTooltip(lookupAppLocalizations(locale).allNotesTitle),
      );
      await openEditor(tester, 'Groceries');

      await mark(tester, find.byKey(const ValueKey('note-text')), 'milk');
      final toolbar = tester.widget<AdaptiveTextSelectionToolbar>(
        find.byType(AdaptiveTextSelectionToolbar),
      );
      final labels = [
        for (final item in toolbar.buttonItems ?? <ContextMenuButtonItem>[])
          item.label ?? item.type.name,
      ];
      expect(labels.take(3), ['copy', label, 'paste']);
      expect(tester.takeException(), isNull);
    });
  }
}
