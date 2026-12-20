import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/relations_view.dart';
import 'package:oldbrainfix/src/tally_entry_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';

/// obf-1237 on the phone: Relate to… in the editor's Add group, the
/// picker and How is it related?, the Relations at the Note's end on
/// both Notes, and removing one with an offer to undo.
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
  /// page, on this Device or [on].
  Future<void> edit(WidgetTester tester, String id, {Store? on}) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final device = on ?? store;
    final book = Notes(device);
    // A second Note opened in one test starts the app afresh.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(OldBrainFixApp(store: device));
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, book, Places(device), book.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// The texts of the cards the picker offers.
  List<String> offered() => [
    for (final element
        in find
            .descendant(
              of: find.byType(RelateToScreen),
              matching: find.byType(NoteCard),
            )
            .evaluate())
      (element.widget as NoteCard).note.text,
  ];

  /// The titles of the Relations the editor shows at the Note's end.
  List<String> shown(WidgetTester tester) => [
    for (final element
        in find
            .descendant(of: key('relations'), matching: find.byType(ListTile))
            .evaluate())
      ((element.widget as ListTile).title as Text).data ?? '',
  ];

  Finder inDialog(Finder finder) =>
      find.descendant(of: find.byType(AlertDialog), matching: finder);

  testWidgets('Relate to… picks a Note and a kind with a note; both Notes '
      'show it, each its own way', (tester) async {
    final trip = notes.capture('Trip to Rome').id;
    tick();
    notes.capture('Groceries');
    tick();
    final day = notes.capture('Day at the Colosseum').id;
    await edit(tester, day);
    expect(key('relations'), findsNothing);

    await tapEditorAction(tester, key('editor-relate'));
    expect(find.byType(RelateToScreen), findsOneWidget);
    // Every other Note, newest first, not this one.
    expect(offered(), ['Groceries', 'Trip to Rome']);
    await tap(
      tester,
      find.descendant(
        of: find.byType(RelateToScreen),
        matching: find.text('Trip to Rome'),
      ),
    );
    expect(inDialog(find.text('How is it related?')), findsOneWidget);
    // Each kind worded from this Note to the one picked.
    for (final words in ['Related to', 'Part of', 'About', 'Met', 'Follows']) {
      expect(inDialog(find.text(words)), findsOneWidget, reason: words);
    }
    await tap(tester, key('relate-kind-${RelationKinds.partOf}'));
    await tester.enterText(key('relate-note'), 'the second day');
    await tap(tester, key('relate-confirm'));

    expect(find.byType(RelateToScreen), findsNothing);
    final held = Relations(store).heldBy(day);
    expect(held, hasLength(1));
    expect(held.single.target, trip);
    expect(held.single.kind, RelationKinds.partOf);
    expect(held.single.note, 'the second day');
    await revealInEditor(tester, key('relations'));
    expect(shown(tester), ['Part of: Trip to Rome']);
    expect(
      find.descendant(of: key('relations'), matching: find.text('Related')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: key('relations'),
        matching: find.text('the second day'),
      ),
      findsOneWidget,
    );

    // The other Note shows it as its part below it (obf-1238), not
    // under Related.
    await edit(tester, trip);
    await revealInEditor(tester, key('part:$day'));
    expect(key('relations'), findsNothing);
    // Its first line opens the other Note.
    await tap(tester, key('part-open:$day'));
    expect(
      tester.widget<NoteEditorScreen>(find.byType(NoteEditorScreen)).noteId,
      day,
    );
  });

  testWidgets('a kind held to the Note already is not offered again', (
    tester,
  ) async {
    final trip = notes.capture('Trip to Rome').id;
    tick();
    final day = notes.capture('Day at the Colosseum').id;
    Relations(store).relate(day, trip, RelationKinds.partOf);
    await edit(tester, day);
    await tapEditorAction(tester, key('editor-relate'));
    await tap(
      tester,
      find.descendant(
        of: find.byType(RelateToScreen),
        matching: find.text('Trip to Rome'),
      ),
    );
    expect(inDialog(find.text('Part of')), findsNothing);
    expect(inDialog(find.text('Related to')), findsOneWidget);
    await tap(tester, inDialog(find.text('Cancel')));
    expect(Relations(store).heldBy(day), hasLength(1));
  });

  testWidgets('Remove Relation removes it at once, and Undo at the top '
      'brings it back with its note', (tester) async {
    final trip = notes.capture('Trip to Rome').id;
    tick();
    final day = notes.capture('Day at the Colosseum').id;
    final id = Relations(store)
        .relate(day, trip, RelationKinds.follows, note: 'by train');
    // Removed from the Note it points at: its holder may be changed here.
    await edit(tester, trip);
    await revealInEditor(tester, key('relations'));
    expect(shown(tester), ['Followed by: Day at the Colosseum']);
    await tap(tester, find.byTooltip('Remove Relation'));
    expect(Relations(store).heldBy(day), isEmpty);
    expect(key('relations'), findsNothing);
    expect(find.text('Relation removed'), findsOneWidget);
    expect(key('relation-remove:$id'), findsNothing);

    await tap(tester, find.text('Undo'));
    final back = Relations(store).heldBy(day);
    expect(back, hasLength(1));
    expect(back.single.kind, RelationKinds.follows);
    expect(back.single.note, 'by train');
    await revealInEditor(tester, key('relations'));
    expect(shown(tester), ['Followed by: Day at the Colosseum']);
  });

  group('the Related section (obf-1352)', () {
    testWidgets('Change Relation changes its kind and its note, worded from '
        'the Note it points at', (tester) async {
      final trip = notes.capture('Trip to Rome').id;
      tick();
      final day = notes.capture('Day at the Colosseum').id;
      final id = Relations(store)
          .relate(day, trip, RelationKinds.follows, note: 'by train');
      await edit(tester, trip);
      await revealInEditor(tester, key('relations'));
      await tap(tester, key('relation-edit:$id'));
      expect(inDialog(find.text('Change Relation')), findsOneWidget);
      expect(inDialog(find.text('Written about in')), findsOneWidget);
      expect(inDialog(find.text('by train')), findsOneWidget);
      await tap(tester, inDialog(find.text('Written about in')));
      await tester.enterText(key('relate-note'), 'on foot');
      await tester.pumpAndSettle();
      await tap(tester, key('relate-confirm'));
      final changed = Relations(store).heldBy(day).single;
      expect(changed.id, id);
      expect(changed.kind, RelationKinds.about);
      expect(changed.target, trip);
      expect(changed.note, 'on foot');
      await revealInEditor(tester, key('relations'));
      expect(shown(tester), ['Written about in: Day at the Colosseum']);
    });

    testWidgets('a kind its holder holds to the Note already is not offered', (
      tester,
    ) async {
      final trip = notes.capture('Trip to Rome').id;
      tick();
      final day = notes.capture('Day at the Colosseum').id;
      final id = Relations(store).relate(day, trip, RelationKinds.partOf);
      Relations(store).relate(day, trip, RelationKinds.about);
      await edit(tester, day);
      await revealInEditor(tester, key('relations'));
      await tap(tester, key('relation-edit:$id'));
      expect(inDialog(find.text('Part of')), findsOneWidget);
      expect(inDialog(find.text('About')), findsNothing);
      await tap(tester, inDialog(find.text('Cancel')));
      expect(
        Relations(store).heldBy(day).firstWhere((r) => r.id == id).kind,
        RelationKinds.partOf,
      );
    });

    testWidgets('the pencil opens the other Note in its own editor, and '
        'closing it comes back', (tester) async {
      final trip = notes.capture('Trip to Rome').id;
      tick();
      final day = notes.capture('Day at the Colosseum').id;
      final id = Relations(store).relate(day, trip, RelationKinds.partOf);
      await edit(tester, day);
      await revealInEditor(tester, key('relations'));
      await tap(tester, key('relation-open:$id'));
      expect(
        tester.widget<NoteEditorScreen>(find.byType(NoteEditorScreen)).noteId,
        trip,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NoteEditorScreen>(find.byType(NoteEditorScreen)).noteId,
        day,
      );
    });

    testWidgets('a Tally\'s row adds an entry to it', (tester) async {
      final anna = PersonNotes(store).add('Anna');
      final met = Tallies(store)
          .makeMetWithPerson(anna, prefix: 'Met with', check: 'Met');
      final id = Relations(store).heldBy(met).single.id;
      await edit(tester, anna);
      await revealInEditor(tester, key('relations'));
      await tap(tester, key('relation-add-entry:$id'));
      expect(find.byType(TallyEntryScreen), findsOneWidget);
      expect(
        tester.widget<TallyEntryScreen>(find.byType(TallyEntryScreen)).noteId,
        met,
      );
    });
  });

  testWidgets('a Relation made on another Device shows as the log changes', (
    tester,
  ) async {
    final trip = notes.capture('Trip to Rome').id;
    tick();
    final day = notes.capture('Day at the Colosseum').id;
    await edit(tester, trip);
    expect(key('relations'), findsNothing);
    Relations(store).relate(day, trip, RelationKinds.about);
    await tester.pumpAndSettle();
    await revealInEditor(tester, key('relations'));
    expect(shown(tester), ['Written about in: Day at the Colosseum']);
  });

  testWidgets('a note of more than 4096 bytes says so and greys Relate', (
    tester,
  ) async {
    notes.capture('Trip to Rome');
    tick();
    final day = notes.capture('Day at the Colosseum').id;
    await edit(tester, day);
    await tapEditorAction(tester, key('editor-relate'));
    await tap(
      tester,
      find.descendant(
        of: find.byType(RelateToScreen),
        matching: find.text('Trip to Rome'),
      ),
    );
    // Fewer letters than 4096, more bytes.
    await tester.enterText(key('relate-note'), 'ä' * 2049);
    await tester.pumpAndSettle();
    expect(
      inDialog(find.text('Too long for a Relation. Shorten the text.')),
      findsOneWidget,
    );
    expect(tester.widget<TextButton>(key('relate-confirm')).onPressed, isNull);
    await tester.enterText(key('relate-note'), 'ä' * 2048);
    await tester.pumpAndSettle();
    await tap(tester, key('relate-confirm'));
    expect(Relations(store).heldBy(day).single.note, 'ä' * 2048);
  });

  testWidgets('a closed locked Area\'s Note is neither offered nor shown', (
    tester,
  ) async {
    store.setPin('2468', iterations: 10);
    final doctor = Places(store).addArea('Doctor').id;
    final pills = notes.capture('Pills', place: doctor).id;
    store.setAreaLocked(doctor, true);
    tick();
    notes.capture('Trip to Rome');
    tick();
    final day = notes.capture('Day at the Colosseum').id;
    Relations(store).relate(day, pills, RelationKinds.related);
    await edit(tester, day);
    await revealInEditor(tester, key('editor-relate'));
    expect(key('relations'), findsNothing);
    await tap(tester, key('editor-relate'));
    expect(offered(), ['Trip to Rome']);
  });

  testWidgets('a Note in the trash offers no Relate to…', (tester) async {
    notes.capture('Trip to Rome');
    tick();
    final day = notes.capture('Day at the Colosseum').id;
    notes.trash(day);
    await edit(tester, day);
    await revealInEditor(tester, key('editor-group-share'));
    await expectInNoEditorGroup(tester, key('editor-relate'));
  });

  testWidgets('a Person shows the last tick and counts of the Tally that '
      'met it, and the Tally the Person (obf-1244)', (tester) async {
    final anna = PersonNotes(store).add('Anna');
    final tallies = Tallies(store);
    final met = tallies.makeMetWithPerson(
      anna,
      prefix: 'Met with',
      check: 'Met',
    );
    final field = tallies.byNote(met)!.fields.single.id;
    tallies.add(met, values: {field: 1}, at: DateTime.utc(2026, 10, 21, 12));
    await edit(tester, anna);
    await revealInEditor(tester, key('relations'));
    expect(shown(tester), ['Met: Met with Anna']);
    expect(find.textContaining('Last: 3 days ago'), findsOneWidget);
    expect(
      find.textContaining('This week 1 · this month 1 · this year 1'),
      findsOneWidget,
    );
    // A tick added while the Person is open shows at once.
    tallies.add(met, values: {field: 1});
    await tester.pumpAndSettle();
    expect(find.textContaining('Last: today'), findsOneWidget);
    expect(
      find.textContaining('This week 2 · this month 2 · this year 2'),
      findsOneWidget,
    );

    await edit(tester, met);
    await revealInEditor(tester, key('relations'));
    expect(shown(tester), ['Met: Anna']);
  });

  group('in a Shared Area', () {
    late Store ben;
    late String trip;
    late String day;
    late String night;

    Map<String, Object?> wire(Map<String, Object?> json) =>
        jsonDecode(jsonEncode(json)) as Map<String, Object?>;

    setUp(() {
      store
        ..applyProfileDefaults(name: 'Desk')
        ..renameOwnProfile('Ann');
      ben = Store.inMemory(clock: () => now)
        ..starterSetOffered = true
        ..alarmSetupDone = true
        ..applyProfileDefaults(name: 'Pixel')
        ..renameOwnProfile('Ben');
      final house = Places(store).addArea('Household').id;
      trip = notes.capture('Trip to Rome', place: house).id;
      tick();
      day = notes.capture('Day at the Colosseum', place: house).id;
      Relations(store).relate(day, trip, RelationKinds.partOf, note: 'Monday');
      tick();
      night = notes.capture('Night at the opera', place: house).id;
      Relations(store).relate(night, trip, RelationKinds.partOf);
      final area = store.share(house);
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

    testWidgets("a Member sees another person's Relation without Remove, and "
        'may not relate their Note', (tester) async {
      expect(ben.mayChange(day), isFalse);
      await edit(tester, day, on: ben);
      await revealInEditor(tester, key('relations'));
      expect(shown(tester), ['Part of: Trip to Rome']);
      expect(find.text('Monday'), findsOneWidget);
      expect(find.byTooltip('Remove Relation'), findsNothing);
      // Nor Change Relation, but the pencil to the other Note (obf-1352).
      expect(find.byTooltip('Change Relation'), findsNothing);
      expect(
        find.descendant(
          of: key('relations'),
          matching: find.byIcon(Icons.edit_outlined),
        ),
        findsOneWidget,
      );
      expect(key('editor-relate'), findsNothing);

      // Its parts without a handle nor a remove button (obf-1238).
      await edit(tester, trip, on: ben);
      await revealInEditor(tester, key('part:$night'));
      expect(key('part:$day'), findsOneWidget);
      expect(key('part-move:$day'), findsNothing);
      expect(key('part-move:$night'), findsNothing);
      expect(find.byTooltip('Take out of this document'), findsNothing);
      expect(key('relations'), findsNothing);
    });
  });
}
