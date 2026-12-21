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

    test('a Note is made a list too, as on the desktop (obf-1355)', () {
      final note = notes.capture('Milk').id;
      final task = store.openAiTask();
      store.drafting(
        task,
        () => store.append(note, ChecklistKeys.kind, ChecklistKeys.kindOf('x')),
      );
      expect(store.pendingSet(task)?.changes, hasLength(1));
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

  group('each change tool, and what it refuses', () {
    test('capture_note takes plain or Markdown, never another format', () {
      change(store, 'capture_note', {'text': 'a', 'textFormat': 'plain'});
      change(store, 'capture_note', {'text': 'b', 'textFormat': 'markdown'});
      expect(
        refused(store, 'capture_note', {'text': 'c', 'textFormat': 'code'}),
        contains('no text format'),
      );
      refused(store, 'capture_note', {'textFormat': 'plain'});
    });

    test('a Note is amended, its section edited, its format set', () {
      final note = notes.capture('Plan\n\n## Monday\nGym').id;
      final amend = change(store, 'amend_note', {'id': note, 'text': 'swim'});
      expect(
        change(store, 'edit_section', {'id': amend, 'text': 'and run'}),
        amend,
      );
      expect(
        change(store, 'set_text_format', {'id': note, 'format': 'plain'}),
        note,
      );
      expect(
        refused(store, 'set_text_format', {'id': note, 'format': 'nope'}),
        contains('no text format nope'),
      );
      expect(
        refused(store, 'set_text_format', {
          'id': 'note:none',
          'format': 'plain',
        }),
        contains('not a Note'),
      );
      expect(
        refused(store, 'set_importance', {'id': note, 'importance': 'huge'}),
        contains('no Importance huge'),
      );
      change(store, 'set_importance', {'id': note, 'importance': 'normal'});
      change(store, 'set_importance', {
        'id': note,
        'importance': 'unimportant',
      });
    });

    test('a list Note keeps its format, and Logins never merge', () {
      final list = notes.capture('Shop').id;
      final login = notes.capture('Bank\nuser: ada').id;
      Logins(store).make(login);
      store.append(list, ChecklistKeys.kind, ChecklistKeys.kindOf('checklist'));
      expect(
        refused(store, 'set_text_format', {'id': list, 'format': 'plain'}),
        contains('not a plain Note'),
      );
      expect(
        refused(store, 'merge_notes', {'id': login, 'into': list}),
        contains('a Login does not merge'),
      );
      final plain = notes.capture('Eggs').id;
      expect(
        refused(store, 'merge_notes', {'id': list, 'into': plain}),
        contains('does not merge into'),
      );
      final other = notes.capture('Bread').id;
      expect(change(store, 'merge_notes', {'id': plain, 'into': other}), plain);
      // A plain Note goes into a list as its Lines (obf-1350).
      final milk = notes.capture('Milk').id;
      expect(change(store, 'merge_notes', {'id': milk, 'into': list}), milk);
    });

    test('a captured detail is removed, an unknown one refused', () {
      final note = notes.capture('Milk').id;
      expect(
        refused(store, 'remove_captured', {'id': note, 'detail': 'nope'}),
        contains('no captured detail nope'),
      );
    });

    test('a Note goes to the trash and comes back', () {
      final note = notes.capture('Milk').id;
      expect(change(store, 'trash_note', {'id': note}), note);
      expect(change(store, 'restore_note', {'id': note}), note);
    });

    test('Areas and Topics are added, renamed, coloured and given icons', () {
      final area = change(store, 'add_area', {'name': 'Home'});
      final topic = change(store, 'add_topic', {'area': area, 'name': 'Bills'});
      expect(
        change(store, 'rename_place', {'id': area, 'name': 'House'}),
        area,
      );
      change(store, 'set_area_colour', {'id': area, 'colour': null});
      change(store, 'set_area_icon', {'id': area, 'icon': null});
      change(store, 'set_topic_icon', {'id': topic, 'icon': null});
      store.acceptPending(store.aiTask!);
      expect(places.areaById(area)?.name, 'House');
      expect(places.topicById(topic), isNotNull);
    });

    test('places are deleted and merged, Notes going where asked', () {
      final home = places.addArea('Home');
      final work = places.addArea('Work');
      final bills = places.addTopic(home.id, 'Bills');
      expect(
        refused(store, 'delete_place', {'id': home.id, 'notesGo': 'away'}),
        contains('notesGo cannot be away'),
      );
      expect(
        change(store, 'delete_place', {'id': bills.id, 'notesGo': 'area'}),
        bills.id,
      );
      expect(
        refused(store, 'merge_places', {'id': work.id, 'into': home.id}),
        contains('may not be merged into'),
      );
      final old = places.addArea('Old');
      expect(
        change(store, 'delete_place', {'id': old.id, 'notesGo': 'unsorted'}),
        old.id,
      );
    });

    test('a place holding a Note Hidden from AI is not merged', () {
      final home = places.addArea('Home');
      final work = places.addArea('Work');
      final post = places.addTopic(work.id, 'Post');
      final mail = places.addTopic(home.id, 'Mail');
      final secret = notes.capture('PIN', place: post.id).id;
      store.setHiddenFromAi(secret, true);
      expect(
        refused(store, 'merge_places', {'id': post.id, 'into': mail.id}),
        contains('can only be merged in the app'),
      );
      expect(
        refused(store, 'delete_place', {'id': work.id, 'notesGo': 'trash'}),
        contains('can only be deleted in the app'),
      );
    });

    test('a Routine is added from a text, rescheduled and tuned', () {
      final routine = change(store, 'add_routine', {
        'text': 'Water the plants',
        'start': '2026-01-05',
        'times': ['08:00', '18:30'],
        'rule': 'FREQ=WEEKLY',
      });
      store.acceptPending(store.aiTask!);
      expect(
        change(store, 'reschedule_routine', {
          'id': routine,
          'start': '2026-02-01',
          'times': ['07:00'],
        }),
        routine,
      );
      change(store, 'set_renag', {'id': routine, 'minutes': 10});
      change(store, 'set_renag', {'id': routine, 'minutes': null});
      change(store, 'set_escalation', {'id': routine, 'after': 3});
      change(store, 'set_sound', {'id': routine, 'sound': null});
      change(store, 'set_heads_ups', {
        'id': routine,
        'minutes': [5, 15],
      });
      expect(change(store, 'trash_routine', {'id': routine}), routine);
      expect(change(store, 'restore_routine', {'id': routine}), routine);
    });

    test('a Routine with a wrong schedule or value is refused', () {
      final base = {
        'text': 'x',
        'start': '2026-01-05',
        'times': ['08:00'],
      };
      expect(
        refused(store, 'add_routine', {...base, 'start': 'Monday'}),
        contains('start is no day'),
      );
      expect(
        refused(store, 'add_routine', {
          ...base,
          'times': ['8 o clock'],
        }),
        contains('not a time HH:MM'),
      );
      expect(
        refused(store, 'add_routine', {...base, 'times': null}),
        contains('times is missing'),
      );
      expect(
        refused(store, 'add_routine', {...base, 'rule': 'FREQ=NEVER'}),
        contains('rule:'),
      );
      expect(
        refused(store, 'add_routine', {
          'start': '2026-01-05',
          'times': ['08:00'],
        }),
        contains('a note or a text is needed'),
      );
      final routine = change(store, 'add_routine', base);
      store.acceptPending(store.aiTask!);
      expect(
        refused(store, 'set_renag', {'id': routine}),
        contains('minutes is missing'),
      );
      expect(
        refused(store, 'set_renag', {'id': routine, 'minutes': 'ten'}),
        contains('minutes is no whole number'),
      );
      expect(
        refused(store, 'set_sound', {'id': routine}),
        contains('sound is missing'),
      );
      expect(
        refused(store, 'set_sound', {'id': routine, 'sound': 3}),
        contains('sound is no name'),
      );
      expect(
        refused(store, 'set_heads_ups', {'id': routine, 'minutes': 5}),
        contains('minutes needs a list'),
      );
      expect(
        refused(store, 'set_heads_ups', {
          'id': routine,
          'minutes': ['soon'],
        }),
        contains('not a number of minutes'),
      );
    });

    test('in a question, a Note is changed only once it was read or '
        'shown there or drafted on in the AI Task (obf-1345)', () {
      final wifi = notes.capture('Wifi at home\nuser: ada').id;
      final router = notes.capture('Router in the hall').id;
      final read = <String>[];
      final shown = <String>[];
      List<AskToolOutput> ask(List<(String, Map<String, Object?>)> calls) =>
          store.askCalls(
            [for (final (i, (n, a)) in calls.indexed) AskToolCall('c$i', n, a)],
            utc,
            mayChange: true,
            read: read,
            shown: shown,
          );
      final [unread] = ask([
        ('make_login', {'id': 'Wifi at home'}),
      ]);
      expect(unread.isError, isTrue);
      expect(
        unread.text,
        'not read yet: $wifi; call read_note {"id":"$wifi"} first, '
        'then call make_login again by what it holds',
      );
      final [opened, made] = ask([
        ('read_note', {'id': wifi}),
        ('make_login', {'id': wifi}),
      ]);
      expect(opened.isError, isFalse);
      expect(made.isError, isFalse, reason: made.text);
      expect(read, [wifi]);
      final [found, edited] = ask([
        (
          'find_notes',
          {
            'words': ['router'],
          },
        ),
        ('edit_note', {'id': router, 'text': 'Router in the attic'}),
      ]);
      expect(found.isError, isFalse);
      expect(edited.isError, isFalse, reason: edited.text);
      expect(shown, contains(router));
      // Without a title holding all its words, in a question: the one
      // Note find_notes finds for them.
      final [mended] = ask([
        ('edit_note', {'id': 'wifi_login', 'text': 'Wifi at home\nuser: ann'}),
      ]);
      expect(mended.text, contains(wifi));
      // Any tool that reads shows the Notes it lists: the Unsorted ones.
      final lamp = notes.capture('Lamp in the hall').id;
      final home = Places(store).addArea('Home').id;
      final [listed, filed] = ask([
        ('list_notes', {'which': 'unsorted'}),
        ('file_note', {'id': lamp, 'place': home}),
      ]);
      expect(listed.isError, isFalse);
      expect(filed.isError, isFalse, reason: filed.text);
      expect(shown, contains(lamp));
      final [captured] = ask([
        ('capture_note', {'text': 'Router'}),
      ]);
      final fresh =
          (jsonDecode(captured.text) as Map<String, Object?>)['id'] as String;
      final [important] = ask([
        ('set_importance', {'id': fresh, 'importance': 'important'}),
      ]);
      expect(important.isError, isFalse, reason: important.text);
    });

    test('a Login is made and set, value by value', () {
      final note = notes.capture('Bank').id;
      change(store, 'make_login', {
        'id': note,
        'username': 'ada',
        'addresses': ['bank.example'],
        'oneTimeCode': '',
      });
      store.acceptPending(store.aiTask!);
      expect(
        refused(store, 'make_login', {'id': note}),
        contains('is a Login already'),
      );
      // A made-up id names the tool that finds it (obf-1345).
      expect(
        refused(store, 'make_login', {'id': 'note:1234'}),
        'not a Note: note:1234; find_notes finds its id',
      );
      // A Note's title, or its words, instead of its id: the one Note
      // whose title holds them all.
      final wifi = notes.capture('Wifi at home\nuser: ada').id;
      expect(change(store, 'make_login', {'id': 'Wifi at home'}), wifi);
      expect(
        change(store, 'set_login', {'id': 'wifi_home', 'username': 'bob'}),
        wifi,
      );
      // Without such a title, outside a question: none is taken.
      expect(
        refused(store, 'set_login', {'id': 'wifi_login', 'username': 'ann'}),
        allOf(startsWith('not a Note: wifi_login; '), contains(wifi)),
      );
      // Several whose titles hold them: none is taken.
      notes.capture('Wifi at home, the guest one');
      expect(
        refused(store, 'merge_notes', {'id': note, 'into': 'Wifi-Home'}),
        contains(' found these, give one of their ids: {"found":2,'),
      );
      // Several found, no title holding all words: none is taken either.
      expect(
        refused(store, 'edit_note', {'id': 'wifi_office', 'text': 'x'}),
        'not a Note: wifi_office; find_notes {"words":["wifi","office"]} '
        'found these, give one of their ids: '
        '${store.askTool('find_notes', {
          'words': ['wifi', 'office'],
        }, utc).text}',
      );
      // A Note this AI Task captured counts.
      final fresh = change(store, 'capture_note', {'text': 'Router'});
      change(store, 'set_importance', {'id': fresh, 'importance': 'important'});
      expect(
        refused(store, 'set_login', {'id': note}),
        contains('nothing to set'),
      );
      change(store, 'set_login', {'id': note, 'addresses': null});
      change(store, 'set_login', {'id': note, 'password': null});
      expect(
        refused(store, 'set_login', {'id': note, 'username': 7}),
        contains('username is no text'),
      );
      expect(
        refused(store, 'set_login', {'id': note, 'addresses': 'bank'}),
        contains('addresses needs a list'),
      );
      expect(
        refused(store, 'set_login', {
          'id': note,
          'addresses': [1],
        }),
        contains('not an address'),
      );
      expect(
        refused(store, 'set_login', {'id': note, 'oneTimeCode': '!!'}),
        contains('no one-time code'),
      );
      final plain = notes.capture('Milk').id;
      expect(
        refused(store, 'set_login', {'id': plain, 'username': 'x'}),
        contains('not a Login'),
      );
    });

    test('a star is set and taken off; a missing flag is refused', () {
      final note = notes.capture('Milk').id;
      expect(
        refused(store, 'set_favourite', {'id': note}),
        contains('favourite is missing'),
      );
      change(store, 'set_favourite', {'id': note, 'favourite': true});
      change(store, 'set_favourite', {'id': note, 'favourite': false});
      store.acceptPending(store.aiTask!);
      expect(store.isStarred(note), isFalse);
    });

    test('a name that is no change tool, and a missing id', () {
      expect(store.askChange('read_note', {}).isError, isTrue);
      expect(store.askChange('read_note', {}).text, 'no tool read_note');
      expect(refused(store, 'edit_note', {'text': 'x'}), 'id is missing');
      expect(refused(store, 'edit_note', 'x'), 'id is missing');
    });
  });
}
