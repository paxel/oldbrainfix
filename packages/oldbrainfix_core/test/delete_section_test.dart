import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'remove_media_test.dart' show syncAll;
import 'shared_areas_test.dart' show exchange;

/// Deleting a Section from its ⋮, and Undo Merge there (obf-1349).
void main() {
  late DateTime now;
  late Store ann;
  late Notes notes;
  late Routines routines;

  // One clock for every Device, as the other tests of two share it.
  DateTime clock() => now = now.add(const Duration(seconds: 1));

  setUp(() {
    now = DateTime.utc(2026, 3, 1, 9);
    ann = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ann');
    notes = Notes(ann);
    routines = Routines(ann);
  });
  tearDown(() => ann.close());

  List<String> ids(Iterable<Section> sections) => [
    for (final s in sections) s.id,
  ];

  group('an Amend\'s Section', () {
    test('goes to the trash: gone from its Note, search and backlinks, '
        'listed in the trash with its Note', () {
      final note = notes.capture('Plumber on Monday');
      final key = notes.amend(note.id, 'Bring the key');
      final kept = notes.amend(note.id, 'Ring twice');
      final linking = notes.capture('See the plumber');
      final link = notes.amend(
        linking.id,
        '[Plumber](${AppLink(AppLinkKind.note, note.id).url})',
        format: TextFormats.markdown,
      );
      expect(Backlinks(ann).to(note.id).map((n) => n.id), [linking.id]);

      expect(notes.mayDeleteSection(key.id), isTrue);
      notes.deleteSection(key.id);
      notes.deleteSection(link.id);

      expect(ids(notes.sections(note.id)), [kept.id]);
      expect(notes.section(key.id), isNull);
      expect(Search(ann).notes('key'), isEmpty);
      expect(Search(ann).notes('twice').map((n) => n.id), [note.id]);
      expect(Backlinks(ann).to(note.id), isEmpty);
      expect(notes.mayDeleteSection(key.id), isFalse);
      // A Note's trash is left as it was.
      expect(notes.trashed(), isEmpty);
      final trashed = notes.trashedSections();
      expect(trashed.map((t) => t.section.id), [link.id, key.id]);
      expect(trashed.last.note.id, note.id);
      expect(trashed.last.section.text, 'Bring the key');
      expect(trashed.last.purgeAt, trashed.last.trashed.add(Notes.trashKeep));
    });

    test('comes back to its place when restored', () {
      final note = notes.capture('Plumber on Monday');
      final first = notes.amend(note.id, 'Bring the key');
      final second = notes.amend(note.id, 'Ring twice');
      notes.deleteSection(first.id);
      notes.restoreSection(first.id);
      expect(ids(notes.sections(note.id)), [first.id, second.id]);
      expect(notes.trashedSections(), isEmpty);
      expect(() => notes.restoreSection(first.id), throwsArgumentError);
    });

    test('a merged Note\'s Section is refused here; it goes as a Note', () {
      final into = notes.capture('Plumber');
      final merged = notes.capture('Plumber number');
      notes.merge(merged.id, into.id);
      expect(() => notes.deleteSection(merged.id), throwsStateError);
    });

    test('is no more listed once its Note is in the trash, and goes with '
        'it when the Note is purged', () {
      final note = notes.capture('Plumber on Monday');
      final key = notes.amend(note.id, 'Bring the key');
      notes.deleteSection(key.id);
      notes.trash(note.id);
      expect(notes.trashedSections(), isEmpty);
      now = now.add(Notes.trashKeep);
      notes.purgeTrash();
      expect(notes.byId(note.id), isNull);
      expect(ann.current(key.id, SectionKeys.type), isNull);
    });

    test('is purged on its own after 30 days, not before', () {
      final note = notes.capture('Plumber on Monday');
      final key = notes.amend(note.id, 'Bring the key');
      notes.deleteSection(key.id);
      final at = notes.trashedSections().single.trashed;
      now = at.add(Notes.trashKeep - const Duration(hours: 1));
      notes.purgeTrash();
      expect(notes.trashedSections().map((t) => t.section.id), [key.id]);
      now = at.add(Notes.trashKeep);
      expect(notes.trashedSections(), isEmpty);
      notes.purgeTrash();
      expect(ann.current(key.id, SectionKeys.type), isNull);
      expect(notes.byId(note.id), isNotNull);
    });

    test('goes at once with "Empty the trash now", counted apart', () {
      final note = notes.capture('Plumber on Monday');
      final key = notes.amend(note.id, 'Bring the key');
      final kept = notes.amend(note.id, 'Ring twice');
      notes.deleteSection(key.id);
      final trash = Trash(ann);
      final toEmpty = trash.toEmpty();
      expect(toEmpty.notes, isEmpty);
      expect(toEmpty.sections, [key.id]);
      expect(toEmpty.isEmpty, isFalse);
      final gone = trash.empty();
      expect(gone.sections, [key.id]);
      expect(ann.current(key.id, SectionKeys.type), isNull);
      expect(ids(notes.sections(note.id)), [kept.id]);
      expect(Trash(ann).toEmpty().isEmpty, isTrue);
    });

    test('its deletion reaches the user\'s other Device', () {
      final desk = Store.inMemory(clock: clock)
        ..applyProfileDefaults(name: 'Ann');
      addTearDown(desk.close);
      final note = notes.capture('Plumber on Monday');
      final key = notes.amend(note.id, 'Bring the key');
      syncAll(desk, ann);
      notes.deleteSection(key.id);
      syncAll(desk, ann);
      expect(Notes(desk).sections(note.id), isEmpty);
      Notes(desk).restoreSection(key.id);
      syncAll(desk, ann);
      expect(ids(notes.sections(note.id)), [key.id]);
    });
  });

  group('a merged Note\'s Section', () {
    test('Delete undoes the Merge and moves the Note to the trash with its '
        'Reminder; restored, it is a Note of its own', () {
      final into = notes.capture('Plumber');
      final merged = notes.capture('Plumber number');
      final reminder = routines.spawn(
        merged.id,
        Schedule(start: Day(2026, 3, 2), times: [ClockTime(8, 0)]),
      );
      notes.merge(merged.id, into.id);
      expect(notes.mayDeleteSection(merged.id), isTrue);

      routines.trashMergedNote(merged.id);
      expect(notes.sections(into.id), isEmpty);
      final gone = notes.byId(merged.id);
      expect(gone?.mergedInto, isNull);
      expect(gone?.isTrashed, isTrue);
      expect(notes.trashed().map((n) => n.id), [merged.id]);
      expect(routines.byId(reminder.id)?.isTrashed, isTrue);

      routines.restoreNote(merged.id);
      expect(notes.byId(merged.id)?.mergedInto, isNull);
      expect(notes.all().map((n) => n.id), contains(merged.id));
      expect(routines.byId(reminder.id)?.isTrashed, isFalse);
    });

    test('its undo brings it back and merges it again', () {
      final into = notes.capture('Plumber');
      final merged = notes.capture('Plumber number');
      notes.merge(merged.id, into.id);
      routines.trashMergedNote(merged.id);
      routines.restoreMergedNote(merged.id, into.id);
      expect(notes.byId(merged.id)?.isTrashed, isFalse);
      expect(notes.byId(merged.id)?.mergedInto, into.id);
      expect(ids(notes.sections(into.id)), [merged.id]);
      // Taken back twice, nothing more is written.
      final mark = ann.currentSeq();
      routines.restoreMergedNote(merged.id, into.id);
      expect(ann.entriesAfter(mark), isEmpty);
    });

    test('its undo leaves it a Note of its own where the target is gone', () {
      final into = notes.capture('Plumber');
      final merged = notes.capture('Plumber number');
      notes.merge(merged.id, into.id);
      routines.trashMergedNote(merged.id);
      notes.trash(into.id);
      routines.restoreMergedNote(merged.id, into.id);
      expect(notes.byId(merged.id)?.isTrashed, isFalse);
      expect(notes.byId(merged.id)?.mergedInto, isNull);
    });

    test('Undo Merge leaves it a Note of its own, as the Note dialog\'s', () {
      final into = notes.capture('Plumber');
      final merged = notes.capture('Plumber number');
      notes.merge(merged.id, into.id);
      notes.undoMerge(merged.id);
      expect(notes.sections(into.id), isEmpty);
      expect(notes.byId(merged.id)?.isTrashed, isFalse);
    });
  });

  group('in a Shared Area', () {
    late Store ben;
    late String area;

    setUp(() {
      ben = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ben');
      area = ann.share(Places(ann).addArea('Office').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    });
    tearDown(() => ben.close());

    test('a Member deletes and restores an Amend of their own', () {
      final note = notes.capture('Toner', place: area);
      syncAll(ben, ann);
      final own = Notes(ben).amend(note.id, 'Ben ordered it');
      expect(Notes(ben).mayDeleteSection(own.id), isTrue);
      Notes(ben).deleteSection(own.id);
      syncAll(ben, ann);
      for (final store in [ann, ben]) {
        expect(Notes(store).sections(note.id), isEmpty);
      }
      Notes(ben).restoreSection(own.id);
      syncAll(ben, ann);
      for (final store in [ann, ben]) {
        expect(ids(Notes(store).sections(note.id)), [own.id]);
      }
    });

    test('a Member\'s Delete of another\'s Amend is refused and, written all '
        'the same, ignored everywhere', () {
      final note = notes.capture('Toner', place: area);
      final amend = notes.amend(note.id, 'Order more');
      syncAll(ben, ann);
      final mark = ben.currentSeq();
      expect(Notes(ben).mayDeleteSection(amend.id), isFalse);
      expect(() => Notes(ben).deleteSection(amend.id), throwsStateError);
      expect(ben.entriesAfter(mark), isEmpty);
      // As a modified app would write it.
      ben.append(amend.id, SectionKeys.trashed, '2026-03-01T09:00:00.000Z');
      syncAll(ben, ann);
      for (final store in [ann, ben]) {
        expect(ids(Notes(store).sections(note.id)), [amend.id]);
      }
    });

    test('a Member may not delete another\'s merged Note', () {
      final into = notes.capture('Toner', place: area);
      final merged = notes.capture('Order more', place: area);
      notes.merge(merged.id, into.id);
      syncAll(ben, ann);
      expect(Notes(ben).mayDeleteSection(merged.id), isFalse);
      expect(() => Routines(ben).trashMergedNote(merged.id), throwsStateError);
    });
  });
}
