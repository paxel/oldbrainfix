import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';
import 'fake_files.dart';
import 'fake_photos.dart';
import 'fake_voice.dart';

/// The Note editor's actions in the four groups of the desktop's Note
/// dialog (obf-1073): This Note, its badges, Add, Share and Tidy, on a
/// bar at the page's bottom, as tabs, a tap choosing one, its buttons
/// under the row, kept chosen on this Device (obf-1239, obf-1286); the
/// top bar keeps its editing actions.
void main() {
  late Store store;
  late Notes notes;
  late Directory dir;

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 11, 24, 8))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    notes = Notes(store);
    dir = Directory.systemTemp.createTempSync('editor_groups_');
  });
  tearDown(() {
    store.close();
    dir.deleteSync(recursive: true);
  });

  Finder key(String name) => find.byKey(ValueKey(name));

  /// Opens the editor of the Note [id] on a phone 360 wide, where the
  /// Device has a camera, a microphone, a gallery and files.
  Future<void> edit(WidgetTester tester, String id) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        photos: FakePhotos(),
        voice: FakeVoice(),
        files: FakeFiles(dir),
      ),
    );
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, Places(store), notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// The keys of the buttons and badges in the group [group], in order.
  List<String> members(WidgetTester tester, String group) => [
    for (final element
        in find
            .descendant(
              of: find.descendant(of: key(group), matching: find.byType(Wrap)),
              matching: find.byWidgetPredicate(
                (w) =>
                    w.key is ValueKey<String> &&
                    (w.key! as ValueKey<String>).value.contains('-'),
              ),
            )
            .evaluate())
      (element.widget.key! as ValueKey<String>).value,
  ];

  testWidgets('four named groups in order, each with its own, and the bar '
      'keeps Undo, Redo, Find, History and Revert', (tester) async {
    final id = notes.capture('oil the hinge').id;
    openEditorGroups(store);
    await edit(tester, id);

    // Under the row of tabs without a heading of its own (obf-1286).
    expect(
      find.descendant(
        of: key('editor-group-this-note'),
        matching: find.text('This Note'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: key('editor-group-this-note'),
        matching: key('note-badges'),
      ),
      findsOneWidget,
    );
    final bar = find.byType(AppBar);
    for (final action in [
      'editor-undo',
      'editor-redo',
      'find-in-note',
      'note-history',
    ]) {
      expect(
        find.descendant(of: bar, matching: key(action)),
        findsOneWidget,
        reason: action,
      );
    }

    // Tabs: only the chosen one's buttons show (obf-1286).
    for (final name in ['add', 'share', 'tidy']) {
      expect(key('editor-group-$name'), findsNothing, reason: name);
    }
    await revealInEditor(tester, key('editor-group-add'));
    expect(key('editor-group-this-note'), findsNothing);
    expect(members(tester, 'editor-group-add'), [
      'badge-add',
      'editor-voice',
      'editor-photo',
      'editor-gallery',
      'editor-paste',
      'attach-file',
      'editor-add-part',
      'editor-relate',
    ]);
    await revealInEditor(tester, key('editor-group-share'));
    expect(key('editor-group-add'), findsNothing);
    expect(members(tester, 'editor-group-share'), [
      'send-note-file',
      'share-note',
      'pack-note',
      'axt-note',
      'nearby-note',
    ]);
    await revealInEditor(tester, key('editor-group-tidy'));
    expect(key('editor-group-share'), findsNothing);
    expect(members(tester, 'editor-group-tidy'), [
      'editor-merge',
      'editor-trash',
    ]);
    // None of them on the bar or in its ⋮ any more.
    for (final action in ['editor-photo', 'editor-merge', 'editor-trash']) {
      expect(
        find.descendant(of: bar, matching: key(action)),
        findsNothing,
        reason: action,
      );
    }
    if (key('bar-more').evaluate().isNotEmpty) {
      await tester.tap(key('bar-more'));
      await tester.pumpAndSettle();
      for (final words in ['Photo', 'Merge into…', 'Move to trash']) {
        expect(
          find.descendant(
            of: find.byType(PopupMenuItem<VoidCallback>),
            matching: find.text(words),
          ),
          findsNothing,
          reason: words,
        );
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Move to trash is filled on the error colour, the others '
      'outlined (obf-1099)', (tester) async {
    final id = notes.capture('oil the hinge').id;
    openEditorGroups(store);
    await edit(tester, id);
    await revealInEditor(tester, key('editor-trash'));
    final scheme = Theme.of(tester.element(key('editor-trash'))).colorScheme;
    Material ground(String name) => tester.widget<Material>(
      find.descendant(of: key(name), matching: find.byType(Material)).first,
    );
    expect(ground('editor-trash').color, scheme.error);
    expect(
      find.descendant(
        of: key('editor-trash'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
      findsOneWidget,
    );
    expect(tester.widget(key('editor-merge')), isA<OutlinedButton>());
    expect(ground('editor-merge').color, isNot(scheme.error));
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    // The Add group's "+" has the outlined button's shape too (obf-1117).
    await revealInEditor(tester, key('badge-add'));
    expect(tester.widget(key('badge-add')), isA<OutlinedButton>());
    expect(
      find.descendant(of: key('badge-add'), matching: find.byIcon(Icons.add)),
      findsOneWidget,
    );
  });

  testWidgets('a screen reader reads a group\'s buttons, no heading over '
      'them (obf-1286)', (tester) async {
    final semantics = tester.ensureSemantics();
    final id = notes.capture('oil the hinge').id;
    openEditorGroups(store, 'add');
    await edit(tester, id);
    await revealInEditor(tester, key('badge-add'));
    expect(
      tester.getSemantics(key('badge-add')),
      // A button as its group's others, which takes the focus too.
      isSemantics(
        label: 'Routine, Reminder, Frog or Session',
        isButton: true,
        hasTapAction: true,
      ),
    );
    // Its tab names it; no heading repeats the name over its buttons.
    expect(
      find.descendant(
        of: key('editor-group-add'),
        matching: find.bySemanticsLabel('Add'),
      ),
      findsNothing,
    );
    semantics.dispose();
  });

  testWidgets('the groups start folded on a bar at the bottom, a tap opens '
      'one in place, and this Device keeps it open (obf-1239)', (tester) async {
    final semantics = tester.ensureSemantics();
    final id = notes.capture('oil the hinge').id;
    await edit(tester, id);
    final bar = key('editor-groups');
    final screen = tester.getRect(find.byType(NoteEditorScreen));
    // On the window, under the Note's text, which moves on its own.
    expect(tester.getRect(bar).bottom, screen.bottom);
    expect(
      tester.getRect(bar).top,
      greaterThanOrEqualTo(tester.getRect(find.byType(ListView)).bottom),
    );
    expect(
      find.descendant(of: find.byType(ListView), matching: key('badge-kind')),
      findsNothing,
    );
    for (final (name, heading, icon) in [
      ('this-note', 'This Note', Icons.tune),
      ('add', 'Add', Icons.add),
      ('share', 'Share', Icons.share_outlined),
      ('tidy', 'Tidy', Icons.cleaning_services_outlined),
    ]) {
      final fold = key('editor-fold-$name');
      expect(
        find.descendant(of: fold, matching: find.text(heading)),
        findsOneWidget,
        reason: name,
      );
      expect(
        find.descendant(of: fold, matching: find.byIcon(icon)),
        findsOneWidget,
        reason: name,
      );
      expect(key('editor-group-$name'), findsNothing, reason: name);
    }
    expect(
      tester.getSemantics(key('editor-fold-add')),
      isSemantics(
        label: 'Add',
        isButton: true,
        hasExpandedState: true,
        isExpanded: false,
        hasTapAction: true,
      ),
    );

    await tester.tap(key('editor-fold-add'));
    await tester.pumpAndSettle();
    // Chosen, its buttons under the row of tabs, the others folded.
    expect(key('editor-group-add'), findsOneWidget);
    expect(key('editor-group-share'), findsNothing);
    expect(
      tester.getRect(key('editor-groups-open')).top,
      greaterThanOrEqualTo(tester.getRect(key('editor-fold-add')).bottom),
    );
    // At most a third of the page, moving on its own.
    expect(
      tester.getRect(key('editor-groups-open')).height,
      lessThanOrEqualTo(screen.height / 3),
    );
    expect(
      tester.getSemantics(key('editor-fold-add')),
      isSemantics(
        label: 'Add',
        isButton: true,
        hasExpandedState: true,
        isExpanded: true,
        hasTapAction: true,
      ),
    );
    expect(store.localSetting(editorGroupOpenSetting), 'add');

    // Another tab takes its place (obf-1286).
    await tester.tap(key('editor-fold-share'));
    await tester.pumpAndSettle();
    expect(key('editor-group-share'), findsOneWidget);
    expect(key('editor-group-add'), findsNothing);
    expect(store.localSetting(editorGroupOpenSetting), 'share');

    // Chosen again the next time on this Device, until a tap on it
    // folds it, leaving only the row.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await edit(tester, id);
    expect(key('editor-group-share'), findsOneWidget);
    await tester.tap(key('editor-fold-share'));
    await tester.pumpAndSettle();
    expect(key('editor-groups-open'), findsNothing);
    for (final name in editorGroups) {
      expect(key('editor-fold-$name'), findsOneWidget, reason: name);
    }
    expect(store.localSetting(editorGroupOpenSetting), isNull);
    semantics.dispose();
  });

  testWidgets('of the groups kept open before, the first is chosen, and '
      'folded it stays folded (obf-1286)', (tester) async {
    final id = notes.capture('oil the hinge').id;
    store
      ..setLocalSetting('editorGroupOpen:share', 'true')
      ..setLocalSetting('editorGroupOpen:tidy', 'true');
    await edit(tester, id);
    expect(key('editor-group-share'), findsOneWidget);
    expect(key('editor-group-tidy'), findsNothing);

    await tester.tap(key('editor-fold-share'));
    await tester.pumpAndSettle();
    expect(key('editor-groups-open'), findsNothing);
    expect(store.localSetting('editorGroupOpen:share'), isNull);
    expect(store.localSetting('editorGroupOpen:tidy'), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await edit(tester, id);
    expect(key('editor-groups-open'), findsNothing);
  });

  testWidgets('a tab this Note does not show leaves the row folded and '
      'is kept (obf-1286)', (tester) async {
    final id = notes.capture('oil the hinge').id;
    // As a newer version's group, or one this Note has nothing in.
    openEditorGroups(store, 'later');
    await edit(tester, id);
    expect(key('editor-groups-open'), findsNothing);
    for (final name in editorGroups) {
      expect(key('editor-fold-$name'), findsOneWidget, reason: name);
    }
    expect(store.localSetting(editorGroupOpenSetting), 'later');
  });

  testWidgets('the bar stands above the keyboard and the format bar on it '
      '(obf-1239)', (tester) async {
    store.advanced = true;
    final id = notes.capture('oil the hinge').id;
    await edit(tester, id);
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    addTearDown(tester.view.resetViewInsets);
    await tester.tap(key('note-text'));
    await tester.pumpAndSettle();
    final formats = find.byKey(const ValueKey('format-bar'));
    expect(formats, findsOneWidget);
    final bar = tester.getRect(key('editor-groups'));
    expect(bar.bottom, lessThanOrEqualTo(tester.getRect(formats).top));
    expect(bar.overlaps(tester.getRect(formats)), isFalse);

    // The keyboard gone, the bar is back at the bottom.
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(
      tester.getRect(key('editor-groups')).bottom,
      tester.getRect(find.byType(NoteEditorScreen)).bottom,
    );
  });
}
