import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'shared_areas_test.dart' show exchange;

/// The wall clock of these tests: UTC.
DateTime utc(DateTime t) => t;

/// A store on a clock that starts on 2026-01-01 at 10:00 UTC and moves
/// one second per read.
Store ticking() {
  var now = DateTime.utc(2026, 1, 1, 10);
  final store = Store.inMemory(
    clock: () => now = now.add(const Duration(seconds: 1)),
  );
  addTearDown(store.close);
  return store;
}

/// The id the change tool [name] drafted for [args].
String change(Store store, String name, Object? args) {
  final out = store.askTool(name, args, utc, mayChange: true);
  expect(out.isError, isFalse, reason: out.text);
  final json = jsonDecode(out.text) as Map<String, Object?>;
  expect(json['pending'], 'kept once the user accepts the AI Task');
  return json['id'] as String;
}

/// The error the change tool [name] answered [args] with.
String refused(Store store, String name, Object? args) {
  final out = store.askTool(name, args, utc, mayChange: true);
  expect(out.isError, isTrue, reason: out.text);
  return out.text;
}

void main() {
  late Store store;
  late Notes notes;
  late Places places;

  setUp(() {
    store = ticking();
    notes = Notes(store);
    places = Places(store);
  });

  group('the opt-in (obf-1288)', () {
    test('off, a change tool is none, and nothing waits', () {
      final note = notes.capture('Milk').id;
      final out = store.askTool('edit_note', {
        'id': note,
        'text': 'Oat milk',
      }, utc);
      expect(out.isError, isTrue);
      expect(out.text, 'no tool edit_note');
      expect(store.aiTask, isNull);
      expect(notes.byId(note)?.text, 'Milk');
    });

    test('off, the request only reads; on, it offers the change tools', () {
      const provider = AskProvider(
        protocol: AskProtocol.openai,
        url: openAiUrl,
        model: 'qwen3:4b',
      );
      Map<String, Object?> body(bool mayChange) => jsonDecode(
        AskConversation(
          provider,
          const [],
          'File what is new',
          'now',
          mayChange: mayChange,
        ).request().body,
      ) as Map<String, Object?>;
      List<String> names(Map<String, Object?> b) => [
        for (final t in b['tools'] as List)
          ((t as Map)['function'] as Map)['name'] as String,
      ];
      String system(Map<String, Object?> b) =>
          ((b['messages'] as List).first as Map)['content'] as String;
      final reads = body(false);
      expect(system(reads), askSystem);
      expect(names(reads), askToolNames);
      final changes = body(true);
      expect(system(changes), askChangeSystem);
      expect(names(changes), [...askToolNames, ...askChangeToolNames]);
    });
  });

  group('a change waits as a Pending Change', () {
    test('the log sees nothing, the phone shows nothing, the AI sees it', () {
      final note = notes.capture('Milk').id;
      final seq = store.currentSeq();
      final area = change(store, 'add_area', {'name': 'Kitchen'});
      expect(change(store, 'file_note', {'id': note, 'place': area}), note);
      expect(store.currentSeq(), seq);
      expect(places.areaById(area), isNull);
      expect(notes.byId(note)?.place, isNull);
      store.forAi(() {
        expect(places.areaById(area)?.name, 'Kitchen');
        expect(notes.byId(note)?.place, area);
      });
      final task = store.aiTask;
      expect(task, isNotNull);
      expect(store.pendingSet(task!)?.shown, isFalse);
      store.acceptPending(task);
      expect(places.areaById(area)?.name, 'Kitchen');
      expect(notes.byId(note)?.place, area);
      expect(store.aiTask, isNull);
    });

    test('Reject leaves everything as it was', () {
      final note = notes.capture('Milk').id;
      final seq = store.currentSeq();
      change(store, 'edit_note', {'id': note, 'text': 'Oat milk'});
      change(store, 'set_importance', {'id': note, 'importance': 'important'});
      expect(store.declinePending(store.aiTask!), isTrue);
      expect(store.currentSeq(), seq);
      expect(notes.byId(note)?.text, 'Milk');
    });

    test('every change goes into the one AI Task, reviewed by kind', () {
      final note = notes.capture('Dentist').id;
      final made = change(store, 'capture_note', {'text': 'Call the bank'});
      change(store, 'edit_note', {'id': note, 'text': 'Dentist on Friday'});
      final routine = change(store, 'add_routine', {
        'note': note,
        'start': '2026-01-09',
        'times': ['09:00'],
      });
      change(store, 'set_favourite', {'id': note, 'favourite': true});
      final task = store.aiTask!;
      final review = store.aiReview(task);
      final kinds = [for (final (kind, _) in review) kind];
      expect(kinds, [
        AiChangeKind.noteAdded,
        AiChangeKind.noteFiled,
        AiChangeKind.noteText,
        AiChangeKind.routine,
        AiChangeKind.other,
      ]);
      final added = review.first.$2.single;
      expect(added.entity, made);
      final routines = review[3].$2.single;
      expect(routines.entity, routine);
      expect(routines.note, note);
      store.acceptPending(task);
      expect(Routines(store).byId(routine)?.noteId, note);
      expect(store.isStarred(note), isTrue);
    });

    test('a change that fails leaves the task as it was', () {
      final note = notes.capture('Milk').id;
      change(store, 'edit_note', {'id': note, 'text': 'Oat milk'});
      final task = store.aiTask!;
      final before = store.pendingSet(task)?.encode();
      refused(store, 'file_note', {'id': note, 'place': 'area:none'});
      expect(store.pendingSet(task)?.encode(), before);
    });

    test('a first change that fails leaves no AI Task behind', () {
      refused(store, 'edit_note', {'id': 'note:none', 'text': 'x'});
      expect(store.aiTask, isNull);
      expect(store.pendingSets, isEmpty);
    });

    test('a Login made waits with its password, nowhere else', () {
      final note = notes.capture('Bank\nuser: ada').id;
      change(store, 'make_login', {'id': note, 'password': 'kiwi-42'});
      expect(Logins(store).isLogin(note), isFalse);
      expect(store.current(note, LoginKeys.password), isNull);
      final review = store.aiReview(store.aiTask!);
      final login = review.firstWhere((g) => g.$1 == AiChangeKind.login);
      expect(
        login.$2.single.changes.map((c) => c.field),
        containsAll([ChecklistKeys.kind, LoginKeys.password]),
      );
      store.acceptPending(store.aiTask!);
      expect(Logins(store).isLogin(note), isTrue);
      expect(store.current(note, LoginKeys.password), 'kiwi-42');
    });
  });

  group('what an AI Task may not do', () {
    test('a Note Hidden from AI does not exist for it', () {
      final hidden = notes.capture('Blood results').id;
      store.setHiddenFromAi(hidden, true);
      final area = places.addArea('Health');
      expect(
        refused(store, 'edit_note', {'id': hidden, 'text': 'x'}),
        contains(hidden),
      );
      refused(store, 'file_note', {'id': hidden, 'place': area.id});
      refused(store, 'set_favourite', {'id': hidden, 'favourite': true});
      expect(store.aiTask, isNull);
    });

    test('nothing is filed into an Area Hidden from AI', () {
      final note = notes.capture('Milk').id;
      final area = places.addArea('Diary');
      store.setHiddenFromAi(area.id, true);
      refused(store, 'file_note', {'id': note, 'place': area.id});
      refused(store, 'delete_place', {'id': area.id, 'notesGo': 'trash'});
      expect(store.aiTask, isNull);
    });

    test("the user's own data, local settings and blobs stay as they are", () {
      final note = notes.capture('Pills').id;
      final routine = Routines(store).spawn(
        note,
        Schedule(
          start: Day(2026, 1, 1),
          times: [ClockTime(8, 0)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      final task = store.openAiTask();
      expect(
        () => store.forAi(
          () => store.drafting(
            task,
            () => store.append(routine.id, '${RoutineKeys.donePrefix}x', 'y'),
          ),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
      expect(
        () => store.drafting(task, () => store.setLocalSetting('k', 'v')),
        throwsStateError,
      );
      expect(
        () => store.drafting(
          task,
          () => store.append('settings', 'theme', 'dark'),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
      expect(store.pendingSet(task)?.changes, isEmpty);
      expect(store.localSetting('k'), isNull);
    });

    test('a Note is made no list, only a Login', () {
      final note = notes.capture('Milk').id;
      final task = store.openAiTask();
      expect(
        () => store.drafting(
          task,
          () =>
              store.append(note, ChecklistKeys.kind, ChecklistKeys.kindOf('x')),
        ),
        throwsA(isA<AiDraftRefused>()),
      );
    });

    test("a Member's phone may not manage the Shared Area", () {
      var now = DateTime.utc(2026, 3, 1, 9);
      DateTime clock() => now = now.add(const Duration(seconds: 1));
      final ann = Store.inMemory(clock: clock)
        ..applyProfileDefaults(name: 'Ann');
      final ben = Store.inMemory(clock: clock)
        ..applyProfileDefaults(name: 'Ben');
      addTearDown(ann.close);
      addTearDown(ben.close);
      final house = Places(ann).addArea('Household');
      final milk = Notes(ann).capture('Buy milk', place: house.id);
      final area = ann.share(house.id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      expect(Places(ben).areaById(house.id), isNotNull);
      refused(ben, 'rename_place', {'id': house.id, 'name': 'Home'});
      refused(ben, 'edit_note', {'id': milk.id, 'text': 'Oat milk'});
      expect(ben.aiTask, isNull);
    });
  });
}
