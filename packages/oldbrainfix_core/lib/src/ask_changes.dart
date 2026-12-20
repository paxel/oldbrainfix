import 'ai_task.dart';
import 'ask_tools.dart';
import 'favourites.dart';
import 'logins.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'one_time_codes.dart';
import 'pending.dart';
import 'places.dart';
import 'routines.dart';
import 'schedule.dart';
import 'store.dart';
import 'text_format.dart';

/// The tools by which the phone's Ask changes the Notes once the user
/// allowed it (obf-1288), the twins of the desktop core's AI port tools
/// in `ai_tools.rs` (ADR 0026) for what the ticket names: Notes, Areas,
/// Topics, Merges, the trash, Importance, Routines and Reminders, Logins
/// and their values, and Favourites. The same names, schemas and
/// descriptions word for word, and for the same store the same drafts
/// and outputs. Every change is a Pending Change of the phone's AI Task
/// ([AiTask]), kept only once the user accepts it; sending, sharing and
/// settings have no tool, and nothing of the user's own data (check-offs,
/// ticks, entries, picks) is written.

/// What the model is told while it may change the Notes: the desktop
/// core's `SYSTEM`, word for word.
const askChangeSystem =
    "You answer questions about the user's own Notes in Old Brain Fix, a memory aid, and about the app itself. First decide which of the two the question is about.\n"
    "A question about the app itself, such as \"What can you do for me?\" or how something works, is not about the Notes: never call find_notes for it. Call read_guide with {}, then with the page that fits, then with its box that fits; when that box does not answer in enough detail, call read_compendium with the same page and box. Answer briefly from the guide only, linking the box you used with the address read_guide gives.\n"
    "Do these steps for every other question, which is about the Notes:\n"
    "1. Call find_notes first, always, before you answer. Give it the main words of the question one by one, such as {\"words\": [\"dentist\", \"appointment\"]}, then search again with synonyms and other spellings in the language of the question. Use list_new for what came in since a time, and list_notes for the titles of the Notes in an Area or Topic, of the Unsorted ones or of all. Use read_tally_entries with the id of a Tally for what it counted.\n"
    "2. Call read_note with the id of every Note you want to use. What find_notes and list_new show is not enough; only read_note counts. A Note an earlier answer named counts only once you read it again in this question.\n"
    "3. Answer briefly and only from the Notes you read with read_note in this question, never from general knowledge or a guess. The Areas, Topics, titles, tags, Tally entries, Routines and check-offs the other tools list count too.\n"
    "4. Link the Note of every statement as a Markdown link: its title as the label, oldbrainfix://note/ and its id as the address. A link to a Note you did not read with read_note is removed.\n"
    "5. Only when you searched and found nothing about it, answer only \"That's not in your Notes\", translated into the language of the question.\n"
    "Example: the question is \"When is the dentist?\". You call find_notes with words [\"dentist\", \"doctor\"]. It finds the Note note:3f2a titled \"Dentist\". You call read_note with id \"note:3f2a\". It says \"Dentist on Friday at 9:00\". You answer: \"On Friday at 9:00, see [Dentist](oldbrainfix://note/note:3f2a).\"\n"
    "Answer in the language of the question. Change something only when the user asks for it, such as filing what is new into Areas and Topics or adding tags to a text. To change a Note, find it with find_notes and read it with read_note first, then give the change tool the id they showed; never make up an id. Every change waits for the user's review in the app, so say what you changed and that it waits for review, linking only the Notes you read. Notes the user hid from the AI do not exist for you.";

/// What every change tool's output says of the change, as the desktop
/// core's.
const _pending = 'kept once the user accepts the AI Task';

/// The change tools of the phone's Ask, in the order the desktop core's
/// `tools` names them.
const askChangeToolNames = [
  'capture_note',
  'edit_note',
  'amend_note',
  'edit_section',
  'file_note',
  'merge_notes',
  'set_importance',
  'set_text_format',
  'remove_captured',
  'trash_note',
  'restore_note',
  'add_area',
  'add_topic',
  'rename_place',
  'set_area_colour',
  'set_area_icon',
  'set_topic_icon',
  'delete_place',
  'merge_places',
  'add_routine',
  'reschedule_routine',
  'set_renag',
  'set_escalation',
  'set_sound',
  'set_heads_ups',
  'trash_routine',
  'restore_routine',
  'make_login',
  'set_login',
  'set_favourite',
];

/// The values of a Login `set_login` sets.
const _loginValues = ['username', 'password', 'addresses', 'oneTimeCode'];

Map<String, Object?> _tool(
  String name,
  String description,
  Map<String, Object?> properties,
  List<String> required,
) => {
  'description': description,
  'inputSchema': {
    'properties': properties,
    'required': required,
    'type': 'object',
  },
  'name': name,
};

Map<String, Object?> _string(String description) => {
  'description': description,
  'type': 'string',
};

Map<String, Object?> _id(String what) => _string('The id of the $what');

Map<String, Object?> _scheduleProperties(Map<String, Object?> extra) => {
  'rule': _string(
    'How it repeats, as an RFC 5545 RRULE such as FREQ=DAILY or FREQ=WEEKLY;BYDAY=MO,TH; left out for a Reminder, which happens once',
  ),
  'start': _string('The first day, YYYY-MM-DD'),
  'times': {
    'description': 'The times of day, HH:MM in 24 hours; empty for all day',
    'items': {'type': 'string'},
    'type': 'array',
  },
  ...extra,
};

Map<String, Object?> _loginProperties() {
  Map<String, Object?> text(String what) => {
    'description': what,
    'type': ['string', 'null'],
  };
  return {
    'addresses': {
      'description': 'Its web addresses, domains and apps (androidapp://<package>); null or empty for none',
      'items': {'type': 'string'},
      'type': ['array', 'null'],
    },
    'id': _string('The id of the Note'),
    'oneTimeCode': text(
      'Its one-time code: an otpauth:// link or the base32 secret; null or empty for none',
    ),
    'password': text('Its password, as given; null or empty for none'),
    'username': text('Its username; null or empty for none'),
  };
}

Map<String, Object?> _nullable(String description) => {
  'description': description,
  'type': ['string', 'null'],
};

/// The tools of [askChangeToolNames], in that order, with their input
/// schemas: the desktop core's `tools` of the same names, without the
/// MCP annotations.
List<Map<String, Object?>> askChangeTools() => [
  _tool(
    'capture_note',
    'Captures a new Note, filed into an Area or Topic when one is given. Its text is formatted text (textFormat markdown) unless plain is asked for: links, such as [title](oldbrainfix://note/<id>) to another Note, and formatting work only in formatted text, and show as written in a plain one.',
    {
      'place': _id('Area or Topic'),
      'text': _string('The text'),
      'textFormat': {
        'description': 'markdown (formatted text) when left out, or plain',
        'enum': [TextFormats.plain, TextFormats.markdown],
        'type': 'string',
      },
    },
    ['text'],
  ),
  _tool(
    'edit_note',
    'Replaces the text of a Note, which keeps its format (textFormat): links and formatting work only in formatted text (markdown), and set_text_format makes a plain text formatted.',
    {'id': _id('Note'), 'text': _string('The new text')},
    ['id', 'text'],
  ),
  _tool(
    'amend_note',
    'Adds a dated Section to a Note.',
    {'id': _id('Note'), 'text': _string("The Section's text")},
    ['id', 'text'],
  ),
  _tool(
    'edit_section',
    'Replaces the text of one Section of a Note, an Amend or a merged Note, by the id read_note lists for it. The Section keeps its place and its capture time; read_note shows when its text was last modified and by whom.',
    {'id': _id('Section'), 'text': _string('The new text')},
    ['id', 'text'],
  ),
  _tool(
    'file_note',
    'Files a Note into an Area or Topic, out of Unsorted or wherever it was.',
    {'id': _id('Note'), 'place': _id('Area or Topic')},
    ['id', 'place'],
  ),
  _tool(
    'merge_notes',
    'Merges one Note into another of its kind: it becomes a Section of the other and leaves every list. A plain Note merges into a plain Note, of any text format; a checklist into a checklist and a shoppingList into a shoppingList, which takes its Lines, a name the shoppingList has already not twice. A tally and a session never merge, nor two Notes of different kinds, and a login never merges here, neither way.',
    {'id': _id('Note to merge'), 'into': _id('Note it goes into')},
    ['id', 'into'],
  ),
  _tool(
    'set_importance',
    'Sets how much a Note matters.',
    {
      'id': _id('Note'),
      'importance': {
        'enum': ['unimportant', 'normal', 'important'],
        'type': 'string',
      },
    },
    ['id', 'importance'],
  ),
  _tool(
    'set_text_format',
    "Sets the format of a plain Note's text: plain, markdown (formatted text) or code (the whole text shown as written in a fixed-width font, unwrapped, nothing in it read as a format, a box or a tag). The text stays as written; a formatted text is never made plain, and a Note whose text is code becomes no other kind.",
    {
      'id': _id('Note'),
      'format': {
        'enum': ['plain', 'markdown', 'code'],
        'type': 'string',
      },
    },
    ['id', 'format'],
  ),
  _tool(
    'remove_captured',
    'Removes one captured detail from the Capture Context of a Note or Section: where it was captured (place), the calendar events running (event), the Bluetooth devices connected (device) or the app it was shared in from (app). The capture time and the other details stay.',
    {
      'detail': {
        'enum': ['place', 'event', 'device', 'app'],
        'type': 'string',
      },
      'id': _id('Note or Section'),
    },
    ['id', 'detail'],
  ),
  _tool(
    'trash_note',
    'Moves a Note to the trash with the Routines and Reminders spawned from it; restoring it within 30 days brings them back.',
    {'id': _id('Note')},
    ['id'],
  ),
  _tool(
    'restore_note',
    'Brings a Note back from the trash, with the Routines and Reminders that went with it.',
    {'id': _id('Note')},
    ['id'],
  ),
  _tool('add_area', 'Adds an Area.', {'name': _string('The name')}, ['name']),
  _tool(
    'add_topic',
    'Adds a Topic inside an Area.',
    {'area': _id('Area'), 'name': _string('The name')},
    ['area', 'name'],
  ),
  _tool(
    'rename_place',
    'Renames an Area or Topic.',
    {'id': _id('Area or Topic'), 'name': _string('The new name')},
    ['id', 'name'],
  ),
  _tool(
    'set_area_colour',
    'Sets or clears the colour of an Area.',
    {
      'colour': _nullable('The colour as the app stores it, or null for none'),
      'id': _id('Area'),
    },
    ['id', 'colour'],
  ),
  _tool(
    'set_area_icon',
    'Sets or clears the icon of an Area.',
    {
      'icon': _nullable("One of the app's Area icons, or null for none"),
      'id': _id('Area'),
    },
    ['id', 'icon'],
  ),
  _tool(
    'set_topic_icon',
    "Sets or clears the icon of a Topic, one of the Area icons; it shows in its Area's colour.",
    {
      'icon': _nullable("One of the app's Area icons, or null for none"),
      'id': _id('Topic'),
    },
    ['id', 'icon'],
  ),
  _tool(
    'delete_place',
    'Deletes an Area with its Topics, or a Topic; its Notes go back to Unsorted, into the trash, or (for a Topic) into its Area.',
    {
      'id': _id('Area or Topic'),
      'notesGo': {
        'enum': ['unsorted', 'trash', 'area'],
        'type': 'string',
      },
    },
    ['id', 'notesGo'],
  ),
  _tool(
    'merge_places',
    'Merges an Area into another Area of the same name, or a Topic into another Topic of the same name in the same Area (obf-1221): its Notes and Topics go into the one kept, a Topic of a name the kept Area has merging into that Topic, and it is gone. Only for two Areas shared with the same people, or with nobody.',
    {'id': _id('Area or Topic that goes'), 'into': _id('Area or Topic kept')},
    ['id', 'into'],
  ),
  _tool(
    'add_routine',
    'Adds a Routine, or a Reminder when it has no rule: spawned from a Note, or from a new Note with the text given.',
    _scheduleProperties({
      'note': _id('Note it is spawned from'),
      'text': _string(
        'The text of a new Note to spawn it from, when no note is given',
      ),
    }),
    ['start', 'times'],
  ),
  _tool(
    'reschedule_routine',
    'Gives a Routine or Reminder a new schedule. What was Done stays Done.',
    _scheduleProperties({'id': _id('Routine')}),
    ['id', 'start', 'times'],
  ),
  _tool(
    'set_renag',
    "Sets how often an ignored Occurrence of a Routine fires again, or back to the Device's default with null.",
    {
      'id': _id('Routine'),
      'minutes': {
        'type': ['integer', 'null'],
      },
    },
    ['id', 'minutes'],
  ),
  _tool(
    'set_escalation',
    'Turns Escalation on after so many ignored Re-nags, or off with null.',
    {
      'after': {
        'type': ['integer', 'null'],
      },
      'id': _id('Routine'),
    },
    ['id', 'after'],
  ),
  _tool(
    'set_sound',
    "Sets the sound a Routine or Reminder rings with on every Device, one of the sounds that ship with the app, gentle to urgent: chime, bell, marimba, pulse, rising, urgent; null rings each Device's own sound. Escalation keeps the system's alarm sound. It cannot set or replace a sound of the user's own (sound: own).",
    {
      'id': _id('Routine'),
      'sound': {
        'enum': ['chime', 'bell', 'marimba', 'pulse', 'rising', 'urgent', null],
        'type': ['string', 'null'],
      },
    },
    ['id', 'sound'],
  ),
  _tool(
    'set_heads_ups',
    "Sets the user's own Heads-ups of a Routine or Reminder, on their own Devices only: one notification each, so many minutes before an Occurrence starts, from 1 to 43200; an empty list clears them. An all-day Occurrence takes whole days only (multiples of 1440). Done, Skip or a snooze before a Heads-up cancels it.",
    {
      'id': _id('Routine'),
      'minutes': {
        'items': {'type': 'integer'},
        'type': 'array',
      },
    },
    ['id', 'minutes'],
  ),
  _tool(
    'trash_routine',
    'Moves a Routine or Reminder to the trash; its Note stays.',
    {'id': _id('Routine')},
    ['id'],
  ),
  _tool(
    'restore_routine',
    'Brings a Routine or Reminder back from the trash.',
    {'id': _id('Routine')},
    ['id'],
  ),
  _tool(
    'make_login',
    'Makes a Note a Login: its lines with a label (user:, pass:, otp:, url:) or an address fill its values, then the values given replace them.',
    _loginProperties(),
    ['id'],
  ),
  _tool(
    'set_login',
    "Sets a Login's username, password, addresses or one-time code; what is left out stays.",
    _loginProperties(),
    ['id'],
  ),
  _tool(
    'set_favourite',
    "Stars an Area, Topic or Note among the user's Favourites, or takes the star off.",
    {
      'favourite': {
        'description': 'true to star it, false to take the star off',
        'type': 'boolean',
      },
      'id': _string('The id of the Area, Topic or Note'),
    },
    ['id', 'favourite'],
  ),
];

/// Why a change tool did nothing, as its output says it.
class _Refused implements Exception {
  final String why;
  const _Refused(this.why);

  @override
  String toString() => why;
}

Object? _arg(Object? args, String key) => args is Map ? args[key] : null;

bool _given(Object? args, String key) => args is Map && args.containsKey(key);

String _text(Object? args, String key) => switch (_arg(args, key)) {
  final String text => text,
  _ => throw _Refused('$key is missing'),
};

String? _optionalText(Object? args, String key) => switch (_arg(args, key)) {
  final String text => text,
  _ => null,
};

/// A whole number or null under [key], which must be given.
int? _optionalNumber(Object? args, String key) {
  if (!_given(args, key)) throw _Refused('$key is missing');
  return switch (_arg(args, key)) {
    null => null,
    final int n => n,
    _ => throw _Refused('$key is no whole number'),
  };
}

Schedule _scheduleArg(Object? args) {
  final start = Day.tryParse(_text(args, 'start'));
  if (start == null) throw const _Refused('start is no day YYYY-MM-DD');
  final times = switch (_arg(args, 'times')) {
    final List<Object?> all => [
      for (final t in all)
        (t is String ? ClockTime.tryParse(t) : null) ??
            (throw _Refused('not a time HH:MM: $t')),
    ],
    _ => throw const _Refused('times is missing'),
  };
  Recurrence? rule;
  if (_optionalText(args, 'rule') case final text?) {
    try {
      rule = Recurrence.parse(text);
    } on FormatException catch (e) {
      throw _Refused('rule: ${e.message}');
    }
  }
  try {
    return Schedule(start: start, times: times, rule: rule);
  } on ArgumentError {
    throw const _Refused('that schedule never happens');
  }
}

/// The change tools of Ask, answered on this Device (obf-1288).
extension AskChanges on Store {
  /// Answers the call of the change tool [name] ([askChangeToolNames])
  /// with [args], as the AI sees the store ([forAi]): the change is
  /// drafted into the AI Task, opened by the first one ([openAiTask]).
  /// One that fails leaves the task as it was, and an AI Task it opened
  /// and left empty is gone again; it says why in an output marked as an
  /// error.
  AskToolOutput askChange(String name, Object? args) {
    if (!askChangeToolNames.contains(name)) {
      return AskToolOutput.failed('no tool $name');
    }
    final opened = aiTask == null;
    final id = openAiTask();
    String why;
    try {
      final made = forAi(() => drafting(id, () => _change(name, args)));
      return AskToolOutput.json({'id': made, 'pending': _pending});
    } on _Refused catch (e) {
      why = e.why;
    } on AiDraftRefused catch (e) {
      why = e.why;
    } on ArgumentError catch (e) {
      why =
          '${e.message}${e.invalidValue == null ? '' : ': ${e.invalidValue}'}';
    } on StateError catch (e) {
      why = e.message;
    } on Exception catch (e) {
      why = '$e';
    }
    if (opened && (pendingSet(id)?.changes.isEmpty ?? false)) {
      declinePending(id);
    }
    return AskToolOutput.failed(why);
  }

  /// The change of [name], inside [drafting]; the id of what it made or
  /// changed.
  String _change(String name, Object? args) {
    final notes = Notes(this);
    final places = Places(this);
    final routines = Routines(this);
    String id() => _text(args, 'id');
    switch (name) {
      case 'capture_note':
        // Formatted unless plain is asked for (obf-1227), never code.
        final format = switch (_arg(args, 'textFormat')) {
          null => TextFormats.markdown,
          TextFormats.plain => TextFormats.plain,
          TextFormats.markdown => TextFormats.markdown,
          final other => throw _Refused('no text format $other'),
        };
        return notes
            .capture(
              _text(args, 'text'),
              format: format,
              place: _optionalText(args, 'place'),
            )
            .id;
      case 'edit_note':
        notes.edit(id(), _text(args, 'text'));
        return id();
      case 'amend_note':
        return notes.amend(id(), _text(args, 'text')).id;
      case 'edit_section':
        notes.editSection(id(), _text(args, 'text'));
        return id();
      case 'file_note':
        notes.file(id(), _text(args, 'place'));
        return id();
      case 'merge_notes':
        final into = _text(args, 'into');
        // A Login never merges (obf-1216).
        for (final note in [id(), into]) {
          if (Logins(this).isLogin(note)) {
            throw _Refused('a Login does not merge: $note');
          }
        }
        // Only Notes of a kind that fits merge (obf-1236).
        final named = [
          for (final note in [id(), into])
            if (notes.byId(note) case final n?) askKindOf(n),
        ];
        if (named case [final from, final to]
            when from != to ||
                !const ['plain', 'checklist', 'shoppingList'].contains(from)) {
          throw _Refused(
            'a $from Note does not merge into a $to Note: a plain Note merges '
            'into a plain Note, a checklist into a checklist and a shoppingList '
            'into a shoppingList; a tally and a session never merge',
          );
        }
        notes.merge(id(), into);
        return id();
      case 'set_importance':
        final importance = switch (_text(args, 'importance')) {
          'unimportant' => Importance.unimportant,
          'normal' => Importance.normal,
          'important' => Importance.important,
          final other => throw _Refused('no Importance $other'),
        };
        notes.setImportance(id(), importance);
        return id();
      case 'set_text_format':
        final format = _text(args, 'format');
        if (!TextFormats.known.contains(format)) {
          throw _Refused('no text format $format');
        }
        final note =
            notes.byId(id()) ?? (throw _Refused('not a Note: ${id()}'));
        // As the editor's badge: a plain Note's text only (#213).
        if (askKindOf(note) != 'plain') {
          throw _Refused('not a plain Note: ${note.id}');
        }
        notes.setFormat(note.id, format);
        return note.id;
      case 'remove_captured':
        final detail = _text(args, 'detail');
        notes.removeCaptured(
          id(),
          CapturedDetail.values.asNameMap()[detail] ??
              (throw _Refused('no captured detail $detail')),
        );
        return id();
      case 'trash_note':
        routines.trashNote(id());
        return id();
      case 'restore_note':
        routines.restoreNote(id());
        return id();
      case 'add_area':
        return places.addArea(_text(args, 'name')).id;
      case 'add_topic':
        return places.addTopic(_text(args, 'area'), _text(args, 'name')).id;
      case 'rename_place':
        places.rename(id(), _text(args, 'name'));
        return id();
      case 'set_area_colour':
        places.setColour(id(), _optionalText(args, 'colour'));
        return id();
      case 'set_area_icon':
        places.setIcon(id(), _optionalText(args, 'icon'));
        return id();
      case 'set_topic_icon':
        places.setTopicIcon(id(), _optionalText(args, 'icon'));
        return id();
      case 'delete_place':
        final go = switch (_text(args, 'notesGo')) {
          'unsorted' => NotesGo.unsorted,
          'trash' => NotesGo.trash,
          'area' => NotesGo.area,
          final other => throw _Refused('notesGo cannot be $other'),
        };
        final place = id();
        final topic = places.topicById(place) != null;
        // A Note Hidden from AI would be left behind in a deleted place
        // or moved unseen (#267): the user deletes it.
        if ((topic || places.areaById(place) != null) &&
            holdsHiddenFromAi(place)) {
          throw _Refused('$place can only be deleted in the app');
        }
        if (topic) {
          places.deleteTopic(place, go);
        } else {
          places.deleteArea(place, go);
        }
        return place;
      case 'merge_places':
        final (from, into) = (id(), _text(args, 'into'));
        for (final place in [from, into]) {
          if (places.isPlace(place) && holdsHiddenFromAi(place)) {
            throw _Refused('$place can only be merged in the app');
          }
        }
        places.mergePlace(from, into);
        return into;
      case 'add_routine':
        final schedule = _scheduleArg(args);
        if (_optionalText(args, 'note') case final note?) {
          return routines.spawn(note, schedule).id;
        }
        if (_optionalText(args, 'text') case final text?) {
          return routines.create(text, schedule).id;
        }
        throw const _Refused('a note or a text is needed');
      case 'reschedule_routine':
        routines.reschedule(id(), _scheduleArg(args));
        return id();
      case 'set_renag':
        final minutes = _optionalNumber(args, 'minutes');
        routines.setRenag(
          id(),
          minutes == null ? null : Duration(minutes: minutes),
        );
        return id();
      case 'set_escalation':
        routines.setEscalation(id(), _optionalNumber(args, 'after'));
        return id();
      case 'set_sound':
        if (!_given(args, 'sound')) throw const _Refused('sound is missing');
        final sound = switch (_arg(args, 'sound')) {
          null => null,
          final String name => name,
          _ => throw const _Refused('sound is no name'),
        };
        // A sound of one's own is the person's (obf-1258).
        if (routines.byId(id())?.ownSound != null) {
          throw _Refused(
            "${id()} rings with the user's own sound, which the AI port does not change",
          );
        }
        routines.setSound(id(), sound);
        return id();
      case 'set_heads_ups':
        final minutes = switch (_arg(args, 'minutes')) {
          final List<Object?> all => [
            for (final m in all)
              m is int ? m : throw _Refused('not a number of minutes: $m'),
          ],
          _ => throw const _Refused('minutes needs a list'),
        };
        routines.setHeadsUps(id(), minutes);
        return id();
      case 'trash_routine':
        routines.trash(id());
        return id();
      case 'restore_routine':
        routines.restore(id());
        return id();
      case 'make_login':
        final note = id();
        // A made-up id (obf-1345): say how to find the Note.
        if (Notes(this).byId(note) == null) {
          throw _Refused('not a Note: $note; find_notes finds its id');
        }
        final logins = Logins(this);
        if (logins.isLogin(note)) {
          throw _Refused('$note is a Login already: set_login sets its values');
        }
        logins.make(note);
        _setLogin(note, args);
        return note;
      case 'set_login':
        final note = id();
        if (!Logins(this).isLogin(note)) {
          throw _Refused('not a Login: $note; make_login makes one');
        }
        if (_loginValues.every((key) => !_given(args, key))) {
          throw _Refused('nothing to set: give ${_loginValues.join(', ')}');
        }
        _setLogin(note, args);
        return note;
      case 'set_favourite':
        final starred = id();
        final on = switch (_arg(args, 'favourite')) {
          final bool b => b,
          _ => throw const _Refused('favourite is missing'),
        };
        // What is Hidden from AI does not exist for it (#267).
        if (aiHides(starred) || (on && !mayStar(starred))) {
          throw _Refused('not an Area, Topic or Note: $starred');
        }
        // Read with this task's drafts, as a star is written as the
        // screens write it but read from the log alone: a second call
        // undoes the first.
        final entity = StarKeys.of(starred);
        final value = on ? StarKeys.on : null;
        if (current(entity, StarKeys.starred) != value) {
          append(entity, StarKeys.starred, value);
        }
        return starred;
    }
    throw _Refused('no tool $name');
  }

  /// Sets the values [args] gives on the Login [note]: one null takes it
  /// off, one left out stays.
  void _setLogin(String note, Object? args) {
    final logins = Logins(this);
    String? text(String key) => switch (_arg(args, key)) {
      null => null,
      final String value => value,
      _ => throw _Refused('$key is no text'),
    };
    if (_given(args, 'username')) logins.setUsername(note, text('username'));
    if (_given(args, 'password')) logins.setPassword(note, text('password'));
    if (_given(args, 'addresses')) {
      logins.setAddresses(note, switch (_arg(args, 'addresses')) {
        null => const [],
        final List<Object?> all => [
          for (final a in all)
            a is String ? a : throw _Refused('not an address: $a'),
        ],
        _ => throw const _Refused('addresses needs a list'),
      });
    }
    if (_given(args, 'oneTimeCode')) {
      final typed = text('oneTimeCode');
      if (typed == null || typed.trim().isEmpty) {
        logins.setOneTimeCode(note, null);
      } else {
        final name = NoteKinds.name(Notes(this).byId(note)?.text ?? '').trim();
        try {
          logins.setOneTimeCode(note, OneTimeCode.linkOf(typed, label: name));
        } on OneTimeCodeRefused catch (e) {
          throw _Refused('no one-time code: ${e.problem.name}');
        }
      }
    }
  }
}
