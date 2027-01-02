import 'dart:convert';

import 'account_categories.dart';
import 'account_notes.dart';
import 'account_statements.dart';
import 'ai_task.dart';
import 'ask_judged.dart';
import 'ask_tools.dart';
import 'checklists.dart';
import 'favourites.dart';
import 'frogs.dart';
import 'logins.dart';
import 'mail.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'one_time_codes.dart';
import 'pending.dart';
import 'person_join.dart';
import 'person_notes.dart';
import 'person_settings.dart';
import 'places.dart';
import 'relations.dart';
import 'routines.dart';
import 'schedule.dart';
import 'sessions.dart';
import 'shopping_lists.dart';
import 'store.dart';
import 'tallies.dart';
import 'tally_units.dart';
import 'text_format.dart';

/// The tools by which the phone's Ask changes the Notes once the user
/// allowed it (obf-1288), the twins of the desktop core's AI port tools
/// in `ai_tools.rs` (ADR 0026): since obf-1355 every change tool the
/// desktop has, as the phone has every feature they change. The same
/// names, schemas and descriptions word for word, and for the same store
/// the same drafts and outputs. Every change is a Pending Change of the
/// phone's AI Task ([AiTask]), kept only once the user accepts it;
/// sending, sharing and the Device's settings have no tool, and nothing
/// of the user's own data (check-offs, ticks, entries, picks,
/// Transactions) is written.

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
    "Answer in the language of the question. Change something only when the user asks for it, such as filing what is new into Areas and Topics or adding tags to a text. To change a Note, find it with find_notes and read it with read_note first, then give the change tool the id they showed; never make up an id. Every change waits under your answer until the user taps Accept there, so say what you changed and that Accept under your answer keeps it, linking only the Notes you read. Notes the user hid from the AI do not exist for you.";

/// What every change tool's output says of the change, as the desktop
/// core's.
const _pending = 'kept once the user accepts it';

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
  'set_code_language',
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
  'make_tally',
  'set_tally',
  'add_tally_field',
  'rename_tally_field',
  'set_tally_field',
  'remove_tally_field',
  'make_session',
  'set_session',
  'make_list',
  'list_to_plain',
  'switch_list',
  'add_line',
  'rename_line',
  'move_line',
  'group_line',
  'set_reappear',
  'remove_line',
  'set_shopping_agenda',
  'set_checklist_agenda',
  'make_frog',
  'frog_to_plain',
  'make_login',
  'set_login',
  'set_favourite',
  'relate_notes',
  'remove_relation',
  'order_parts',
  'make_person',
  'set_person',
  'join_persons',
  'make_account',
  'set_account',
  'set_import_columns',
  'add_category',
  'rename_category',
  'set_payee_rule',
  'set_up_mailbox',
];

/// The values of a Login `set_login` sets.
const _loginValues = ['username', 'password', 'addresses', 'oneTimeCode'];

/// The bank details `make_account` and `set_account` set (obf-1363).
const _accountDetails = ['iban', 'bic', 'holder'];

const _makeAccountSays =
    "Makes a Note an Account (a household book) in a currency: its first line stays its name. The currency is fixed once made. iban, bic and holder set its bank details when given. With person, it is someone else's bank account that Person holds by a Relation oldbrainfix.holds: the currency may be left out, and it stays out of the user's Finances.";

const _setAccountSays =
    "Sets an Account's bank details: its IBAN, its bank's BIC and its holder; what is left out stays, an empty one removes it. Whether it is the user's own is the user's to set.";

const _ibanSays =
    'The IBAN, with or without spaces; one whose check fails is kept and marked';

const _bicSays = 'The BIC of its bank';

const _holderSays = 'The name of its holder as the bank has it';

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

/// A Tally's field as a tool takes it.
Map<String, Object?> _fieldProperties() => {
  'check': {
    'description': 'A Check field: a box per entry, a tick counting as 1, summed; it has no unit and no rule, and stays a Check field. A number field when left out',
    'type': 'boolean',
  },
  'name': _string("The field's name, such as Push-ups"),
  'rule': {
    'description': 'How the sets of an entry and a bar with several entries count: their sum or the largest; by the kind of unit when left out',
    'enum': ['sum', 'max'],
    'type': 'string',
  },
  'target': {
    'description': "The target per bar of the Tally's charts (a day, week, month or year, as the Tally's bar says), in the field's unit; none when left out",
    'type': 'number',
  },
  'unit': _string(
    'The unit: one the app knows (kg, g, km, m, cm, km/h, °C, °, h, min, s) or any word; none when left out',
  ),
};

/// A Tally's own settings (#264), as a tool takes them.
Map<String, Object?> _tallyProperties() => {
  'bar': {
    'description': 'How long a bar of its charts is; its targets count per bar. A day when never set',
    'enum': ['day', 'week', 'month', 'year'],
    'type': 'string',
  },
  'sets': {
    'description': 'How many sets an entry starts with, 1 to 99: above 1 an entry holds that many sets, each a row across its number fields, such as 60 kg × 10 three times; 1 for none. 1 when never set',
    'type': 'integer',
  },
};

/// The values of a Person `set_person` sets, and its fields of one line
/// by them.
const _personLines = {
  'prefix': PersonKeys.prefix,
  'givenName': PersonKeys.givenName,
  'middleName': PersonKeys.middleName,
  'familyName': PersonKeys.familyName,
  'suffix': PersonKeys.suffix,
  'company': PersonKeys.company,
  'role': PersonKeys.role,
  'website': PersonKeys.website,
};
const _personLists = ['birthday', 'phones', 'emails', 'addresses'];

/// The fields `join_persons` takes picks for, by their names there
/// (obf-1281).
const _joinPicks = {
  'name': JoinFields.name,
  'description': JoinFields.description,
  'prefix': PersonKeys.prefix,
  'givenName': PersonKeys.givenName,
  'middleName': PersonKeys.middleName,
  'familyName': PersonKeys.familyName,
  'suffix': PersonKeys.suffix,
  'birthday': PersonKeys.birthday,
  'company': PersonKeys.company,
  'role': PersonKeys.role,
  'website': PersonKeys.website,
};

/// A Person's values as `make_person` and `set_person` take them.
Map<String, Object?> _personProperties() {
  Map<String, Object?> list(String what, Map<String, Object?> item) => {
    'description': what,
    'items': item,
    'type': ['array', 'null'],
  };
  Map<String, Object?> labelled(String value, String what) => {
    'properties': {
      'label': _string(
        'What it is for, such as home, work or mobile; may be empty',
      ),
      value: _string(what),
    },
    'required': [value],
    'type': 'object',
  };
  return {
    'addresses': list(
      'Its postal addresses in their order; null or empty for none',
      {
        'properties': {
          'country': _string('The country, such as DE'),
          'label': _string(
            'What it is for, such as home or work; may be empty',
          ),
          'locality': _string('The city, town or village'),
          'postalCode': _string('The postal code'),
          'region': _string('The state, province or county'),
          'street': _string(
            'The street and house number, further lines after a line break',
          ),
        },
        'type': 'object',
      },
    ),
    'birthday': _nullable(
      'Its birthday: YYYY-MM-DD, or --MM-DD when the year is not known; null or empty for none',
    ),
    'company': _nullable(
      'The company the person works for; null or empty for none',
    ),
    'emails': list(
      'Its email addresses in their order; null or empty for none',
      labelled('address', 'The email address'),
    ),
    'familyName': _nullable('The family name; null or empty for none'),
    'givenName': _nullable('The given name; null or empty for none'),
    'id': _string('The id of the Note'),
    'middleName': _nullable('Further given names; null or empty for none'),
    'phones': list(
      'Its phone numbers in their order; null or empty for none',
      labelled('number', 'The phone number as written'),
    ),
    'prefix': _nullable(
      'Titles before the name, such as Dr.; null or empty for none',
    ),
    'role': _nullable("The person's role or job; null or empty for none"),
    'suffix': _nullable(
      'Additions after the name, such as Jr.; null or empty for none',
    ),
    'website': _nullable("The person's web address; null or empty for none"),
  };
}

/// The words of [text], lowercased, without "note": what a made-up id
/// or a title is compared by (obf-1345).
List<String> _wordsOf(String text) => [
  for (final w in text.split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)))
    if (w.isNotEmpty && w.toLowerCase() != 'note') w.toLowerCase(),
];

/// The arguments of the change tool [name] that name a Note, as its
/// schema describes them (obf-1345).
List<String> _noteArgs(String name) {
  bool namesANote(Object? property) {
    final d = property is Map ? property['description'] : null;
    return d is String &&
        d.startsWith('The id of the Note') &&
        d != 'The id of the Note or Section';
  }

  return [
    for (final tool in askChangeTools())
      if (tool['name'] == name)
        if ((tool['inputSchema'] as Map?)?['properties']
            case final Map<String, Object?> p)
          for (final MapEntry(:key, :value) in p.entries)
            if (namesANote(value)) key,
  ];
}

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
    'Merges one Note into another of its kind: it becomes a Section of the other and leaves every list. A plain Note merges into a plain Note, of any text format, and into a checklist or a shoppingList, each line of its text becoming a Line; a checklist or a shoppingList into a checklist or a shoppingList, which takes its Lines, flat in a shoppingList; into a shoppingList a name it has already never twice. A tally and a session never merge, nor other Notes of different kinds, and a login never merges here, neither way.',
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
    'set_code_language',
    "Sets the language a Note's Code text is coloured by (obf-1036), as the text format badge picks it: one of the grammars list_code_languages names, by its scope such as source.rust, or an empty text for none. The text stays as written; only a Note whose text is code takes one.",
    {
      'id': _id('Note'),
      'language': _string(
        "The grammar's scope, such as source.rust; empty for none",
      ),
    },
    ['id', 'language'],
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
      'icon': _nullable(
        "One of the app's Area icons, or one emoji, or null for none",
      ),
      'id': _id('Area'),
    },
    ['id', 'icon'],
  ),
  _tool(
    'set_topic_icon',
    "Sets or clears the icon of a Topic, one of the Area icons, shown in its Area's colour, or one emoji.",
    {
      'icon': _nullable(
        "One of the app's Area icons, or one emoji, or null for none",
      ),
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
  ..._setUpTools(),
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
  _tool(
    'relate_notes',
    'Gives a Note a Relation to another Note, of a kind and with an optional note about it; both Notes show it, read_note lists it under relations. The Note given it holds it, and the kind reads from it to the other: axt.related (the two are related), oldbrainfix.part_of (it is part of the other), oldbrainfix.about (it is about the other), oldbrainfix.met (it met the other), oldbrainfix.follows (it follows the other) or oldbrainfix.holds (it, a Person, holds the other, an Account of a bank account). Refused for a Note in the trash or merged, for the Note itself and where the Note holds a Relation of that kind to the other already.',
    {
      'id': _id('Note that holds the Relation'),
      'kind': {'enum': RelationKinds.all, 'type': 'string'},
      'note': _string('A note about the Relation, empty when left out'),
      'other': _id('other Note'),
    },
    ['id', 'other', 'kind'],
  ),
  _tool(
    'remove_relation',
    'Removes a Relation from both Notes, by its id and the Note that holds it, as read_note lists them: the Note read when holds is true, else the other Note.',
    {
      'id': _id('Note that holds the Relation'),
      'relation': _string('The id of the Relation'),
    },
    ['id', 'relation'],
  ),
  _tool(
    'order_parts',
    "Sets the order of a Note's parts, the Notes that are part of it, as it shows them below itself as one document; read_note lists them under parts. Give the ids of its parts in the new order; a part left out keeps its place.",
    {
      'id': _id('Note the parts are part of'),
      'parts': {
        'description': 'The ids of its parts in the new order',
        'items': {'type': 'string'},
        'type': 'array',
      },
    },
    ['id', 'parts'],
  ),
  _tool(
    'make_person',
    'Makes a Note a Person (a contact): its first line stays the name shown and the rest its notes, then the values given are set.',
    _personProperties(),
    ['id'],
  ),
  _tool(
    'set_person',
    "Sets a Person's name parts, birthday, phone numbers, email and postal addresses, company, role or website; what is left out stays, a list given replaces the whole list.",
    _personProperties(),
    ['id'],
  ),
  _tool(
    'join_persons',
    "Joins two Persons that are one person into one (obf-1281): the Person kept (id) takes the other's values where it has none, and the phone numbers, email and postal addresses of both, each once. Where both hold a field differently, picks says which to take: left, the kept Person's and the default, right, the other's, or both, for name and description only (the other's name becomes the first line of the description; both descriptions are kept). The other Person's Routines and Reminders, its Relations and the app links to it move to the kept Person, and it goes to the trash. Read both with read_note first.",
    {
      'id': _string('The id of the Person to keep'),
      'other': _string(
        'The id of the Person joined into it, then moved to the trash',
      ),
      'picks': {
        'description': 'Which value to take of each field both hold differently; one left out takes left',
        'properties': {
          for (final name in _joinPicks.keys)
            name: {
              'enum': name == 'name' || name == 'description'
                  ? ['left', 'right', 'both']
                  : ['left', 'right'],
              'type': 'string',
            },
        },
        'type': ['object', 'null'],
      },
    },
    ['id', 'other'],
  ),
  _tool(
    'make_account',
    _makeAccountSays,
    {
      'bic': _string(_bicSays),
      'currency': _string(
        'The currency, an ISO 4217 code such as EUR; left out only with person',
      ),
      'holder': _string(_holderSays),
      'iban': _string(_ibanSays),
      'id': _string('The id of the Note'),
      'person': _string(
        "The id of the Note of the Person who holds it, for someone else's bank account; left out for the user's own",
      ),
    },
    ['id'],
  ),
  _tool(
    'set_account',
    _setAccountSays,
    {
      'bic': _string(_bicSays),
      'holder': _string(_holderSays),
      'iban': _string(_ibanSays),
      'id': _string("The id of the Account's Note"),
    },
    ['id'],
  ),
  _tool(
    'set_import_columns',
    "Sets the columns the user's CSV bank statements of an Account are imported by, each by its header name as the bank writes it: the date and the amount needed; the payee of money out and of money in, the status and the reference empty or left out for none; the text a list of columns whose values are joined, empty for none. A row whose status is vorgemerkt or pending is left out; every column not set is kept as the transaction's details. The next CSV import of that Account reads the file by them.",
    {
      'amount': _column('the amount, money out negative'),
      'date': _column('the day it counts for'),
      'note': _string("The id of the Account's Note"),
      'payeeIn': _column('who paid, for money in; empty for none'),
      'payeeOut': _column('who was paid, for money out; empty for none'),
      'reference': _column(
        "the bank's reference of the booking; empty for none",
      ),
      'status': _column('the status, booked or pending; empty for none'),
      'text': {
        'description': 'The header names of the columns of the purpose or text, in their order; empty for none',
        'items': {'type': 'string'},
        'type': 'array',
      },
    },
    ['note', 'date', 'amount'],
  ),
  _tool(
    'add_category',
    "Adds a category to the end of the user's list, its value the name given. Refused for a name the list or Transfer shows already.",
    {'name': _string('The name, one line')},
    ['name'],
  ),
  _tool(
    'rename_category',
    "Gives a category of the user's list a new name; the transactions keep it and show the new name.",
    {'category': _category(''), 'name': _string('The new name, one line')},
    ['category', 'name'],
  ),
  _tool(
    'set_payee_rule',
    "Gives a payee a category: every later transaction of that payee, typed or imported, gets it. An empty category removes the payee's rule.",
    {
      'category': _category(', Transfer included; empty to remove the rule'),
      'payee': _string(
        'The payee, such as REWE; case and spaces around it do not count',
      ),
    },
    ['payee', 'category'],
  ),
  _tool(
    'set_up_mailbox',
    'Sets up the mailbox the user forwards Mails to: its IMAP server over TLS (host), port and username. The password is never set here: the user types it in the app. A password kept stays while the server and username stay; with another server or username the user types it again. The Mails go into the Area Mail the mailbox has, made with the first Mail.',
    {
      'host': _string('The IMAP server, such as imap.example.org'),
      'port': {
        'description': 'The port of IMAP over TLS, 993 when left out',
        'type': 'integer',
      },
      'username': _string('The username, often the mail address'),
    },
    ['host', 'username'],
  ),
];

Map<String, Object?> _column(String what) =>
    _string('The header name of the column of $what');

Map<String, Object?> _category(String what) =>
    _string('The category, by its value or name$what');

/// The tools that set up Tallies, Sessions, Checklists, Shopping Lists
/// and Frogs, in the order the desktop core's `set_up_tools` names them.
List<Map<String, Object?>> _setUpTools() {
  const pool = {
    'description': 'The Notes of the Tallies it picks from, in the order Rolling goes through them',
    'items': {'type': 'string'},
    'type': 'array',
  };
  const picking = {
    'description': 'How it picks: random, rolling (through the pool in its order) or least (the fewest entries first); rolling when left out',
    'enum': ['random', 'rolling', 'least'],
    'type': 'string',
  };
  const count = {
    'description': 'How many Tallies an Occurrence picks, 1 to 99',
    'type': 'integer',
  };
  const agenda = {
    'enum': ['off', 'count', 'lines'],
    'type': 'string',
  };
  return [
    _tool(
      'make_tally',
      'Makes a Note a Tally with the fields given, which takes it out of Unsorted, with its bar length and its number of sets when given. A Checklist or Shopping List is never a Tally.',
      {
        ..._tallyProperties(),
        'fields': {
          'description': 'At least one field',
          'items': {
            'properties': _fieldProperties(),
            'required': ['name'],
            'type': 'object',
          },
          'type': 'array',
        },
        'id': _id('Note'),
      },
      ['id', 'fields'],
    ),
    _tool(
      'set_tally',
      "Sets a Tally's bar length or its number of sets; what is left out stays.",
      {..._tallyProperties(), 'id': _id('Note')},
      ['id'],
    ),
    _tool(
      'add_tally_field',
      'Adds a field to a Tally, a number or a Check field, or makes a Note a Tally with its first field.',
      {..._fieldProperties(), 'id': _id('Note')},
      ['id', 'name'],
    ),
    _tool(
      'rename_tally_field',
      'Renames a field of a Tally.',
      {
        'field': _id('field'),
        'id': _id('Note'),
        'name': _string('The new name'),
      },
      ['id', 'field', 'name'],
    ),
    _tool(
      'set_tally_field',
      'Sets the unit, the target or the rule of a field of a Tally; what is left out stays. A unit of another kind is refused while entries hold values for the field, and a Check field takes only a target.',
      {
        'field': _id('field'),
        'id': _id('Note'),
        'rule': {
          'enum': ['sum', 'max'],
          'type': 'string',
        },
        'target': {
          'description': "The target per bar of the Tally's charts in the field's unit, or null for none",
          'type': ['number', 'null'],
        },
        'unit': _string('The new unit'),
      },
      ['id', 'field'],
    ),
    _tool(
      'remove_tally_field',
      'Removes a field from a Tally. The values its entries hold stay, and it can be brought back on the screen.',
      {'field': _id('field'), 'id': _id('Note')},
      ['id', 'field'],
    ),
    _tool(
      'make_session',
      'Sets up a Note as a Session, which picks Tallies from its pool for each Occurrence of every Routine and Reminder of the Note: a plain Note by its id, or a new Note with the text given. With a schedule (start and times) it also spawns a Routine that runs it; without one the Session runs on no Agenda until add_routine gives the Note one.',
      _scheduleProperties({
        'count': count,
        'note': _id('plain Note to set up'),
        'picking': picking,
        'pool': pool,
        'text': _string(
          'The text of a new Note to set up, when no note is given',
        ),
      }),
      ['pool'],
    ),
    _tool(
      'set_session',
      "Changes the setup of a Session's Note, for every Routine that runs it: its pool, count, picking rule or the count of single weekdays; what is left out stays. The schedules are its Routines', changed with reschedule_routine.",
      {
        'count': count,
        'id': _id("Session's Note"),
        'picking': picking,
        'pool': pool,
        'weekdayCounts': {
          'additionalProperties': {
            'type': ['integer', 'null'],
          },
          'description': 'The count of single weekdays, 1 for Monday to 7 for Sunday, such as {"6": 2}; null takes a weekday\'s own count away',
          'type': 'object',
        },
      },
      ['id'],
    ),
    _tool(
      'make_list',
      'Makes a Note a Checklist or a Shopping List: every line not blank becomes a Line, on a Checklist under the line above when it starts with a space, but a first line that looks like a heading, a Markdown heading ("# Weekly", any level) or a line ending in ":", stays as the list\'s name, a heading without its "#"; without one the list has no name. A text with a line marked "✓ " is refused, as that Line would be checked.',
      {
        'id': _id('Note'),
        'list': {
          'enum': ['checklist', 'shoppingList'],
          'type': 'string',
        },
      },
      ['id', 'list'],
    ),
    _tool(
      'list_to_plain',
      'Turns a Checklist or Shopping List back into a plain Note: every Line becomes a line of its text.',
      {'id': _id('Note')},
      ['id'],
    ),
    _tool(
      'switch_list',
      'Makes a Checklist a Shopping List, or a Shopping List a Checklist: its Lines that show carry over in their order, at the top, each with the reappear time of a new Line; the text stays. A list with a checked or struck Line is refused, as that Line would be checked again.',
      {'id': _id('Note')},
      ['id'],
    ),
    _tool(
      'add_line',
      'Adds a Line to a Checklist, at the end or at a place, or to the end of a Shopping List. On a Shopping List a name it holds already adds nothing; one that is checked is refused, as adding it would bring it back.',
      {
        'at': {
          'description': 'Checklist only: its place among the Lines, from 0; at the end when left out',
          'type': 'integer',
        },
        'id': _id('Note'),
        'text': _string("The Line's text"),
        'under': {
          'description': 'Checklist only: in the group of the Line above',
          'type': 'boolean',
        },
      },
      ['id', 'text'],
    ),
    _tool(
      'rename_line',
      'Renames a Line of a Checklist or Shopping List.',
      {'id': _id('Line'), 'text': _string('The new text')},
      ['id', 'text'],
    ),
    _tool(
      'move_line',
      'Moves a Line of a Checklist, with its group, to just before another Line, or to the end. A single Line put before a Line of a group joins that group. On a Shopping List an open Line moves to just before another open Line, or after the open ones; a struck Line does not move.',
      {
        'before': _string(
          'The id of the Line it goes before; the end when left out',
        ),
        'id': _id('Line'),
      },
      ['id'],
    ),
    _tool(
      'group_line',
      'Puts a Line of a Checklist into the group of the Line above it, or back to the top.',
      {
        'id': _id('Line'),
        'under': {
          'description':
              'true for the group of the Line above, false for the top',
          'type': 'boolean',
        },
      },
      ['id', 'under'],
    ),
    _tool(
      'set_reappear',
      'Sets how long a Line of a Shopping List stays struck through once checked: none (it stays struck until a time is set), once (gone once checked; what a new Line has), or after a count of days, weeks, months or years (months and years by the calendar, to the last day of a shorter month).',
      {
        'id': _id('Line'),
        'reappear': {
          'enum': ['none', 'once', 'after'],
          'type': 'string',
        },
        'count': {
          'description': 'for after: how many of the unit, 1 to 99',
          'maximum': Reappear.maxCount,
          'minimum': 1,
          'type': 'integer',
        },
        'unit': {
          'description': 'for after',
          'enum': [for (final unit in ReappearUnit.values) unit.name],
          'type': 'string',
        },
      },
      ['id', 'reappear'],
    ),
    _tool(
      'remove_line',
      'Deletes a Line of a Checklist or Shopping List; on a Checklist its group comes up to the top. It can be restored on the screen.',
      {'id': _id('Line')},
      ['id'],
    ),
    _tool(
      'set_shopping_agenda',
      "Sets how a Shopping List shows on the user's own Agenda, on their own Devices only: off (never), count (one row with the number of its open Lines) or lines (each open Line on a row of its own, and each Line checked today struck through on its row until the day ends, unless agendaHidesChecked). Otherwise a list with no open Line never shows.",
      {'agenda': agenda, 'id': _id('Note')},
      ['id', 'agenda'],
    ),
    _tool(
      'set_checklist_agenda',
      "Sets how a Checklist without a Routine shows on the user's own Agenda, on their own Devices only: off (never), count (one row with the number of its open Lines) or lines (its name with each open Line under it, the default, and each Line checked today struck through in its place until the day ends, unless agendaHidesChecked). Otherwise a list with no open Line never shows; a Checklist with a Routine shows as its Occurrence instead.",
      {'agenda': agenda, 'id': _id('Note')},
      ['id', 'agenda'],
    ),
    _tool(
      'make_frog',
      'Makes a Frog of a Note: a job with no time, done once, offered on the Agenda to eat one a day. A Note has one open Frog at a time.',
      {'id': _id('Note')},
      ['id'],
    ),
    _tool(
      'frog_to_plain',
      "Turns a Note's open Frog back into a plain Note: the Frog goes to the trash, the Note stays.",
      {'id': _id('Note')},
      ['id'],
    ),
  ];
}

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

/// The texts under [key], which must be given.
List<String> _strings(Object? args, String key) => switch (_arg(args, key)) {
  final List<Object?> all => [
    for (final v in all)
      v is String ? v : throw _Refused('$key holds no text: ${_shown(v)}'),
  ],
  _ => throw _Refused('$key is missing'),
};

/// [value] as JSON writes it, as a refusal of the desktop core names it.
String _shown(Object? value) => jsonEncode(value);

/// The bank detail under [key] of `make_account` and `set_account`
/// (obf-1363): its text, null when left out or null.
String? _detailArg(Object? args, String key) => switch (_arg(args, key)) {
  null => null,
  final String text => text,
  _ => throw _Refused('$key is no text'),
};

/// The whole number under `count`; null when it is left out.
int? _count(Object? args) {
  if (!_given(args, 'count')) return null;
  return switch (_arg(args, 'count')) {
    final int n => n,
    _ => throw const _Refused('count is no whole number'),
  };
}

TallyRule? _ruleArg(Object? args) => switch (_optionalText(args, 'rule')) {
  null => null,
  final rule =>
    TallyRule.values.asNameMap()[rule] ??
        (throw _Refused('no rule $rule: sum or max')),
};

SessionRule? _pickingArg(Object? args) =>
    switch (_optionalText(args, 'picking')) {
      null => null,
      final rule =>
        SessionRule.values.asNameMap()[rule] ??
            (throw _Refused('no picking rule $rule')),
    };

/// The reappear time `set_reappear` asks for: `reappear` none, once or
/// after, the last with `count` from 1 to 99 and `unit`.
Reappear _reappearArg(Object? args) {
  switch (_text(args, 'reappear')) {
    case 'none':
      return Reappear.unset;
    case 'once':
      return Reappear.once;
    case 'after':
      final name = _text(args, 'unit');
      final unit =
          ReappearUnit.values.asNameMap()[name] ??
          (throw _Refused('no unit $name'));
      final count = _count(args) ?? (throw const _Refused('count is missing'));
      if (count < 1 || count > Reappear.maxCount) {
        throw _Refused('count $count is not from 1 to 99');
      }
      return Reappear.after(count, unit);
    case final other:
      throw _Refused('no reappear time $other');
  }
}

/// The picks `join_persons` was given, by the field of each; none for
/// none (obf-1281).
Map<String, JoinPick> _picksOf(Object? picks) {
  if (picks == null) return const {};
  if (picks is! Map<Object?, Object?>) {
    throw const _Refused('picks needs an object');
  }
  final out = <String, JoinPick>{};
  for (final MapEntry(:key, :value) in picks.entries) {
    final field =
        _joinPicks['$key'] ?? (throw _Refused('no field to pick: $key'));
    final both = JoinFields.offersBoth(field);
    out[field] = switch (value) {
      'left' => JoinPick.left,
      'right' => JoinPick.right,
      'both' when both => JoinPick.both,
      _ => throw _Refused('$key: left or right${both ? ', or both' : ''}'),
    };
  }
  return out;
}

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
  /// [wall] is this Device's clock, for a Shopping List's struck Lines;
  /// the system's local time when left out. One that fails leaves the
  /// task as it was, and an AI Task it opened and left empty is gone
  /// again; it says why in an output marked as an error.
  AskToolOutput askChange(
    String name,
    Object? args, {
    WallClock? wall,
    List<String>? read,
  }) {
    if (!askChangeToolNames.contains(name)) {
      return AskToolOutput.failed('no tool $name');
    }
    final clock = wall ?? ((DateTime utc) => utc.toLocal());
    final opened = aiTask == null;
    final id = openAiTask();
    final waited = pendingSet(id)?.drafts.length ?? 0;
    // A Note this task drafted on counts as read.
    final known = read == null
        ? null
        : [
            ...read,
            for (final d
                in pendingSet(id)?.changes.whereType<PendingDraft>() ??
                    const <PendingDraft>[])
              d.entity,
          ];
    String why;
    try {
      final made = forAi(
        () => drafting(id, () {
          // Looked up while drafting: a Note this task captured counts.
          final resolved = _noteIds(name, args, clock, known);
          return _setUp(name, resolved, clock) ??
              {'id': _change(name, resolved), 'pending': _pending};
        }),
      );
      // Which drafts are this call's, for the chat (obf-1418).
      noteAskCall([
        for (final d
            in pendingSet(id)?.drafts.skip(waited) ?? const <PendingDraft>[])
          d.entity,
      ]);
      return AskToolOutput.json(made);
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

  /// [args] of the change tool [name] with each argument that names a
  /// Note by its schema holding a Note's id (obf-1345). A model that
  /// gives a Note's title, or its words, instead gets the one Note whose
  /// title holds all those words, or without one, in Ask's question, the
  /// one Note `find_notes` finds for them; with none or several the tool
  /// is refused, with the Notes `find_notes` finds for them. With the Notes
  /// [read] in Ask's question (and those its AI Task drafted on), one not
  /// among them is not changed: the model is told to read it first. As
  /// the desktop core's `note_ids`.
  Object? _noteIds(
    String name,
    Object? args,
    WallClock wall,
    List<String>? read,
  ) {
    if (args is! Map) return args;
    final notes = Notes(this);
    final resolved = {...args};
    void readFirst(String id) {
      if (read == null || read.contains(id)) return;
      throw _Refused(
        'not read yet: $id; call read_note ${jsonEncode({'id': id})} first, '
        'then call $name again by what it holds',
      );
    }

    for (final key in _noteArgs(name)) {
      final id = args[key];
      if (id is! String) continue;
      if (notes.byId(id) != null) {
        readFirst(id);
        continue;
      }
      // An id of a Note's form names that Note, never a title.
      final words = id.startsWith('note:') ? const <String>[] : _wordsOf(id);
      if (words.isEmpty) {
        throw _Refused('not a Note: $id; find_notes finds its id');
      }
      final search = {'words': words};
      final found = askTool('find_notes', search, wall);
      final shown = found.isError ? null : jsonDecode(found.text);
      final listed = shown is Map ? shown['notes'] : null;
      final titled = [
        if (listed is List)
          for (final n in listed)
            if (n is Map)
              if (_wordsOf(n['title'] is String ? n['title'] as String : '')
                  case final title when words.every(title.contains))
                if (n['id'] case final String noteId) noteId,
      ];
      // Else, in Ask's question only, where the Note must be read before
      // it changes, the one Note find_notes finds at all.
      final only = [
        if (read != null)
          if (listed case [{'id': final String id}]) id,
      ];
      if ((titled.isEmpty ? only : titled) case [final one]) {
        readFirst(one);
        resolved[key] = one;
        continue;
      }
      if (listed is List && listed.isNotEmpty) {
        throw _Refused(
          'not a Note: $id; find_notes ${jsonEncode(search)} found these, '
          'give one of their ids: ${found.text}',
        );
      }
      throw _Refused('not a Note: $id; find_notes finds its id');
    }
    return resolved;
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
        // Only Notes of a kind that fits merge (obf-1236), a plain Note
        // into a list too (obf-1350), and a list into the other (obf-1351).
        const lists = ['checklist', 'shoppingList'];
        final named = [
          for (final note in [id(), into])
            if (notes.byId(note) case final n?) askKindOf(n),
        ];
        if (named case [final from, final to]
            when !(from == to && from == 'plain') &&
                !(const ['plain', ...lists].contains(from) &&
                    lists.contains(to))) {
          throw _Refused(
            'a $from Note does not merge into a $to Note: a plain Note merges '
            'into a plain Note, a checklist or a shoppingList, a checklist or '
            'a shoppingList into a checklist or a shoppingList; a tally and a '
            'session never merge',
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
      case 'set_code_language':
        final language = _text(args, 'language');
        final note =
            notes.byId(id()) ?? (throw _Refused('not a Note: ${id()}'));
        // As the badge: a Code text only, and a grammar known here.
        if (note.textFormat != TextFormats.code) {
          throw _Refused(
            'the text of ${note.id} is not code: set_text_format makes it code first',
          );
        }
        if (language.isNotEmpty && grammars.byScope(language) == null) {
          throw _Refused(
            'no code language $language: list_code_languages names them',
          );
        }
        notes.setCodeLanguage(note.id, language);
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

  /// One set-up of a Tally, Session, Checklist, Shopping List or Frog, a
  /// Relation or the order of parts, a Person, an Account, a category or
  /// payee rule, an Account's import columns or the mailbox (obf-1355),
  /// inside [drafting], as the desktop core's `ai_set_up`; its output.
  /// Null for a tool it has not: [_change] answers that one.
  Map<String, Object?>? _setUp(String name, Object? args, WallClock wall) {
    final tallies = Tallies(this);
    final sessions = Sessions(this);
    final checklists = Checklists(this);
    final shopping = ShoppingLists(this);
    final frogs = Frogs(this);
    String id() => _text(args, 'id');
    String field() => _text(args, 'field');
    Map<String, Object?> done(String id) => {'id': id, 'pending': _pending};
    switch (name) {
      case 'make_tally':
        final note = id();
        _refuseCode(note);
        if (tallies.isTally(note)) {
          throw _Refused(
            '$note is a Tally already: add_tally_field adds a field',
          );
        }
        final fields = switch (_arg(args, 'fields')) {
          final List<Object?> all when all.isNotEmpty => all,
          _ => throw const _Refused('fields needs at least one field'),
        };
        final made = [for (final f in fields) _addField(note, f)];
        _setTally(note, args);
        return {'fields': made, 'id': note, 'pending': _pending};
      case 'add_tally_field':
        final note = id();
        final made = _addField(note, args);
        return {'field': made, 'id': note, 'pending': _pending};
      case 'rename_tally_field':
        tallies.renameField(id(), field(), _text(args, 'name'));
        return done(id());
      case 'set_tally_field':
        final (note, fieldId) = (id(), field());
        var set = false;
        if (_optionalText(args, 'unit') case final unit?) {
          tallies.setUnit(note, fieldId, unit);
          set = true;
        }
        if (_given(args, 'target')) {
          final unit =
              tallies.byNote(note)?.field(fieldId)?.unit ??
              (throw _Refused('not a field of $note: $fieldId'));
          final base = switch (_arg(args, 'target')) {
            null => null,
            final num v => TallyUnits.toBase(
              v.toDouble(),
              unit,
              UnitSystem.metric,
            ),
            _ => throw const _Refused('target is no number'),
          };
          tallies.setTarget(note, fieldId, base);
          set = true;
        }
        if (_ruleArg(args) case final rule?) {
          tallies.setRule(note, fieldId, rule);
          set = true;
        }
        if (!set) {
          throw const _Refused(
            'nothing to set: give a unit, a target or a rule',
          );
        }
        return done(note);
      case 'set_tally':
        final note = id();
        if (!tallies.isTally(note)) throw _Refused('not a Tally: $note');
        if (!_setTally(note, args)) {
          throw const _Refused(
            'nothing to set: give a bar or a number of sets',
          );
        }
        return done(note);
      case 'remove_tally_field':
        tallies.hideField(id(), field());
        return done(id());
      case 'make_session':
        final pool = _strings(args, 'pool');
        final count = _count(args) ?? 1;
        final rule = _pickingArg(args) ?? SessionRule.rolling;
        final scheduled = [
          'start',
          'times',
          'rule',
        ].any((key) => _given(args, key));
        final schedule = scheduled ? _scheduleArg(args) : null;
        final note = _optionalText(args, 'note');
        final text = _optionalText(args, 'text');
        String made;
        String? routine;
        if (note != null && schedule != null) {
          _refuseCode(note);
          final session = sessions.spawn(
            note,
            schedule,
            pool: pool,
            count: count,
            rule: rule,
          );
          (made, routine) = (session.setup.noteId, session.routine.id);
        } else if (note != null) {
          _refuseCode(note);
          sessions.make(note, pool: pool, count: count, rule: rule);
          made = note;
        } else if (text != null && schedule != null) {
          final session = sessions.create(
            text,
            schedule,
            pool: pool,
            count: count,
            rule: rule,
          );
          (made, routine) = (session.setup.noteId, session.routine.id);
        } else if (text != null) {
          final trimmed = text.trim();
          if (trimmed.isEmpty) {
            throw const _Refused('the text must not be empty');
          }
          made = Notes(this).capture(trimmed).id;
          sessions.make(made, pool: pool, count: count, rule: rule);
        } else {
          throw const _Refused('a note or a text is needed');
        }
        return {'id': made, 'pending': _pending, 'routine': routine};
      case 'set_session':
        final note = id();
        var set = false;
        if (_given(args, 'pool')) {
          final pool = _strings(args, 'pool');
          // The Tallies Hidden from AI it held stay, unseen (#267).
          if (sessions.setupOf(note) case final setup?) {
            for (final hidden in hiddenOf(setup.pool)) {
              if (!pool.contains(hidden)) pool.add(hidden);
            }
          }
          sessions.setPool(note, pool);
          set = true;
        }
        if (_count(args) case final count?) {
          sessions.setCount(note, count);
          set = true;
        }
        if (_pickingArg(args) case final rule?) {
          sessions.setRule(note, rule);
          set = true;
        }
        if (_given(args, 'weekdayCounts')) {
          final days = switch (_arg(args, 'weekdayCounts')) {
            final Map<Object?, Object?> days => days,
            _ => throw const _Refused('weekdayCounts is no object'),
          };
          // In the order of their names, as the desktop core reads them.
          final named = [for (final key in days.keys) '$key']..sort();
          for (final key in named) {
            final weekday =
                int.tryParse(key) ?? (throw _Refused('no weekday $key'));
            final count = switch (days[key]) {
              null => null,
              final int n => n,
              _ => throw _Refused('the count of $weekday is no whole number'),
            };
            sessions.setCountOn(note, weekday, count);
            set = true;
          }
        }
        if (!set) {
          throw const _Refused(
            'nothing to set: give a pool, a count, a picking rule or weekdayCounts',
          );
        }
        return done(note);
      case 'make_list':
        final note = id();
        // The Lines the typed text becomes (#309), its first line among
        // them unless it is a heading.
        if (Notes(this).byId(note) case final n?
            when listOfText(
              n.text,
              markdown: n.textFormat == TextFormats.markdown,
            ).lines.any((l) => l.checked)) {
          throw _Refused(
            'the text of $note has lines marked "✓ ", which would be checked Lines, and an AI Task checks nothing: take the marks out with edit_note first, or leave this to the user',
          );
        }
        switch (_text(args, 'list')) {
          case 'checklist':
            checklists.makeFromText(note);
          case 'shoppingList':
            shopping.makeFromText(note);
          case final other:
            throw _Refused('no list $other');
        }
        return done(note);
      case 'list_to_plain':
        final note = id();
        switch (_listOf(note)) {
          case 'checklist':
            checklists.toPlain(note);
          case null:
            throw _Refused('neither a Checklist nor a Shopping List: $note');
          case _:
            shopping.toPlain(note, wall);
        }
        return done(note);
      case 'switch_list':
        final note = id();
        final ticked = switch (_listOf(note)) {
          'checklist' =>
            checklists.byNote(note)?.lines.any((l) => l.checked) ?? false,
          null => throw _Refused(
            'neither a Checklist nor a Shopping List: $note',
          ),
          _ => shopping.byNote(note, wall)?.lines.any((l) => l.struck) ?? false,
        };
        if (ticked) {
          throw _Refused(
            '$note has checked Lines, which would be checked again in the other list, and an AI Task checks nothing: leave this to the user',
          );
        }
        shopping.switchList(note, wall);
        return done(note);
      case 'add_line':
        final (note, text) = (id(), _text(args, 'text'));
        final String line;
        switch (_listOf(note)) {
          case 'checklist':
            final at = switch (_arg(args, 'at')) {
              final int at when at >= 0 => at,
              _ => null,
            };
            line = checklists.add(
              note,
              text,
              at: at,
              indent: _arg(args, 'under') == true,
            );
          case null:
            throw _Refused('neither a Checklist nor a Shopping List: $note');
          case _:
            final wanted = ShoppingLists.nameKey(text);
            final list = shopping.byNote(note, wall);
            final checked = [
              ...?list?.struck,
              ...?list?.gone,
            ].any((l) => ShoppingLists.nameKey(l.text) == wanted);
            if (checked) {
              throw _Refused(
                '$note holds a checked Line of that name, and adding it would bring it back, which only the user does',
              );
            }
            line = shopping.add(note, text, wall);
        }
        return {'id': note, 'line': line, 'pending': _pending};
      case 'rename_line':
        final (line, text) = (id(), _text(args, 'text'));
        if (_listOfLine(line) == 'checklist') {
          checklists.rename(line, text);
        } else {
          shopping.rename(line, text);
        }
        return done(line);
      case 'move_line':
        final line = id();
        final before = _optionalText(args, 'before');
        if (_listOfLine(line) == 'checklist') {
          checklists.move(line, before: before);
        } else {
          shopping.move(line, wall, before: before);
        }
        return done(line);
      case 'group_line':
        final line = id();
        if (_listOfLine(line) != 'checklist') {
          throw _Refused('not a Line of a Checklist: $line');
        }
        final under = switch (_arg(args, 'under')) {
          final bool under => under,
          _ => throw const _Refused('under is missing'),
        };
        checklists.indent(line, under: under);
        return done(line);
      case 'set_reappear':
        final line = id();
        if (_listOfLine(line) != 'shoppingList') {
          throw _Refused('not a Line of a Shopping List: $line');
        }
        shopping.setReappear(line, _reappearArg(args));
        return done(line);
      case 'remove_line':
        final line = id();
        if (_listOfLine(line) == 'checklist') {
          checklists.delete(line);
        } else {
          shopping.delete(line);
        }
        return done(line);
      case 'set_shopping_agenda':
        final note = id();
        final code = _text(args, 'agenda');
        final shows =
            ListOnAgenda.parse(code) ??
            (throw _Refused('no way to show $code'));
        shopping.setOnAgenda(note, shows);
        return done(note);
      case 'set_checklist_agenda':
        final note = id();
        final code = _text(args, 'agenda');
        final shows =
            ListOnAgenda.parse(code) ??
            (throw _Refused('no way to show $code'));
        if (!checklists.mayShowOnAgenda(note)) {
          throw _Refused('not a Checklist without a Routine: $note');
        }
        checklists.setOnAgenda(note, shows);
        return done(note);
      case 'make_frog':
        final note = id();
        final frog = frogs.spawn(note);
        return {'frog': frog.id, 'id': note, 'pending': _pending};
      case 'frog_to_plain':
        final note = id();
        final open = [
          for (final f in frogs.ofNote(note))
            if (!f.isDone) f.id,
        ];
        if (open.isEmpty) throw _Refused('no open Frog of $note');
        open.forEach(frogs.trash);
        return done(note);
      case 'relate_notes':
        final note = id();
        final other = _text(args, 'other');
        final kind = _text(args, 'kind');
        // Only the kinds the app makes (obf-1237).
        if (!RelationKinds.all.contains(kind)) {
          throw _Refused(
            'not a kind of Relation: $kind; one of ${RelationKinds.all.join(', ')}',
          );
        }
        Relations(this)
            .relate(note, other, kind, note: _optionalText(args, 'note') ?? '');
        return done(note);
      case 'remove_relation':
        final note = id();
        Relations(this).remove(note, _text(args, 'relation'));
        return done(note);
      case 'order_parts':
        final note = id();
        Relations(this).orderParts(note, _strings(args, 'parts'));
        return done(note);
      case 'make_person':
        final note = id();
        final persons = PersonNotes(this);
        if (persons.isPerson(note)) {
          throw _Refused(
            '$note is a Person already: set_person sets its values',
          );
        }
        persons.make(note);
        _setPerson(note, args);
        return done(note);
      case 'join_persons':
        final keep = id();
        final other = _text(args, 'other');
        final join = PersonJoin(this);
        if (!join.mayJoin(keep, other)) {
          throw _Refused(
            '$other may not be joined into $keep: two Persons in the lists '
            'that may be changed here, in one Area or neither in a Shared Area',
          );
        }
        final picks = _picksOf(_arg(args, 'picks'));
        // Only this Join moves the other's Routines (ADR 0087).
        joiningPersons(other, keep, () => join.join(keep, other, picks: picks));
        return done(keep);
      case 'set_person':
        final note = id();
        if (!PersonNotes(this).isPerson(note)) {
          throw _Refused('not a Person: $note; make_person makes one');
        }
        final names = [..._personLines.keys, ..._personLists];
        if (names.every((key) => !_given(args, key))) {
          throw _Refused('nothing to set: give ${names.join(', ')}');
        }
        _setPerson(note, args);
        return done(note);
      // An Account, the user's own, or with person someone else's bank
      // account that Person holds (obf-1363, ADR 0092): never Mine set
      // by the AI.
      case 'make_account':
        final note = id();
        final accounts = AccountNotes(this);
        if (accounts.isAccount(note)) {
          throw _Refused(
            '$note is an Account already; its currency is fixed, '
            'set_account sets its bank details',
          );
        }
        final person = _optionalText(args, 'person');
        final typed = _optionalText(args, 'currency');
        final currency = typed == null
            ? null
            : AccountCurrencies.codeOf(typed) ??
                  (throw _Refused(
                    'no currency: $typed; an ISO 4217 code such as EUR',
                  ));
        final iban = _detailArg(args, 'iban');
        final bic = _detailArg(args, 'bic');
        final holder = _detailArg(args, 'holder');
        if (person != null) {
          if (!PersonNotes(this).isPerson(person)) {
            throw _Refused('not a Person: $person');
          }
          accounts.makeHeld(
            note,
            person,
            currency: currency,
            iban: iban,
            bic: bic,
            holder: holder,
          );
          return done(note);
        }
        accounts.make(
          note,
          currency ??
              (throw const _Refused(
                'currency is missing; an ISO 4217 code such as EUR',
              )),
        );
        if (iban != null || bic != null || holder != null) {
          accounts.setDetails(note, iban: iban, bic: bic, holder: holder);
        }
        return done(note);
      case 'set_account':
        final note = id();
        final accounts = AccountNotes(this);
        final account =
            accounts.byNote(note) ??
            (throw _Refused('not an Account: $note; make_account makes one'));
        if (_accountDetails.every((key) => !_given(args, key))) {
          throw _Refused('nothing to set: give ${_accountDetails.join(', ')}');
        }
        String? value(String key, String? held) =>
            _given(args, key) ? _detailArg(args, key) : held;
        accounts.setDetails(
          note,
          iban: value('iban', account.iban),
          bic: value('bic', account.bic),
          holder: value('holder', account.holder),
        );
        return done(note);
      // The person's categories and payee rules (obf-1246, ADR 0079),
      // named with the English words; read with this task's drafts, so a
      // second call builds on the first.
      case 'add_category':
        final name = _text(args, 'name');
        final categories = AccountCategories(this);
        if (!categories.mayAdd(name)) {
          throw _Refused(
            'not a new category: $name; a name of one line, not starting with oldbrainfix., that neither the list nor Transfer shows',
          );
        }
        categories.addCategory(name);
        return {'category': name.trim(), 'pending': _pending};
      case 'rename_category':
        final given = _text(args, 'category');
        final name = _text(args, 'name');
        final categories = AccountCategories(this);
        final value = switch (categories.valueNamed(given)) {
          final value? when value != AccountKeys.transferCategory => value,
          _ => throw _Refused(
            'not a category of the list: $given; read_categories lists them',
          ),
        };
        if (!categories.mayRename(value, name)) {
          throw _Refused(
            'not a new name: $name; a name of one line, not starting with oldbrainfix., that neither another category nor Transfer shows',
          );
        }
        categories.renameCategory(value, name);
        return {'category': value, 'name': name.trim(), 'pending': _pending};
      case 'set_payee_rule':
        final payee = _text(args, 'payee');
        // Only an empty category given removes the rule.
        final given = _text(args, 'category');
        final categories = AccountCategories(this);
        final value = given.trim().isEmpty
            ? null
            : categories.valueNamed(given) ??
                  (throw _Refused(
                    'not a category: $given; read_categories lists them, add_category adds one',
                  ));
        categories.setPayeeRule(payee, value);
        return {
          'category': value,
          'payee': AccountCategories.payeeKey(payee),
          'pending': _pending,
        };
      // The columns an Account's CSV statements are imported by (obf-1247,
      // ADR 0080), a setting of the person's.
      case 'set_import_columns':
        final note = _text(args, 'note');
        if (AccountNotes(this).byNote(note) == null) {
          throw _Refused('not an Account: $note');
        }
        final date = _text(args, 'date');
        final amount = _text(args, 'amount');
        final text = _arg(args, 'text') == null
            ? const <String>[]
            : _strings(args, 'text');
        final columns =
            ImportColumns.of(
              date: date,
              amount: amount,
              payeeOut: _optionalText(args, 'payeeOut'),
              payeeIn: _optionalText(args, 'payeeIn'),
              text: text,
              status: _optionalText(args, 'status'),
              reference: _optionalText(args, 'reference'),
            ) ??
            (throw const _Refused(
              'a date and an amount column, by their header names',
            ));
        AccountStatements(this).setImportColumns(note, columns);
        return {
          'columns': {
            'amount': columns.amount,
            'date': columns.date,
            'payeeIn': columns.payeeIn,
            'payeeOut': columns.payeeOut,
            'reference': columns.reference,
            'status': columns.status,
            'text': columns.text,
          },
          'note': note,
          'pending': _pending,
        };
      // The mailbox's server, port and username (obf-1323, ADR 0089), a
      // setting of the person; never its password.
      case 'set_up_mailbox':
        final port = switch (_arg(args, 'port')) {
          null => MailKeys.imapsPort,
          final int port => port,
          _ => throw const _Refused('port is a whole number'),
        };
        final setup = Mail(this).setUp(
          host: _text(args, 'host'),
          port: port,
          username: _text(args, 'username'),
        );
        return {
          'hasPassword': setup.hasPassword,
          'host': setup.host,
          'pending': _pending,
          'port': setup.port,
          'username': setup.username,
        };
    }
    return null;
  }

  /// Refuses a Note whose text is code, which becomes no other kind.
  void _refuseCode(String note) {
    if (Notes(this).byId(note)?.textFormat == TextFormats.code) {
      throw _Refused(
        'the text of $note is code: set_text_format makes it plain first',
      );
    }
  }

  /// The list the Note [note] is, as `read_note` names its kind:
  /// `checklist`, `shoppingList`, `login`, `person` or `account`; null
  /// for none.
  String? _listOf(String note) =>
      switch (parseListKind(current(note, ChecklistKeys.kind))?.list) {
        ChecklistKeys.checklist => 'checklist',
        ShoppingKeys.shopping => 'shoppingList',
        LoginKeys.login => 'login',
        PersonKeys.person => 'person',
        AccountKeys.account => 'account',
        _ => null,
      };

  /// The list the Line [line] belongs to: `checklist` or `shoppingList`.
  String _listOfLine(String line) {
    final note = line.startsWith(ChecklistKeys.linePrefix)
        ? current(line, ChecklistKeys.note)
        : null;
    if (note == null) throw _Refused('not a Line: $line');
    return _listOf(note) ?? (throw _Refused('not a Line of a list: $line'));
  }

  /// Adds the field [field] asks for to the Note [note], its target given
  /// in its unit; the field's id.
  String _addField(String note, Object? field) {
    final name = _text(field, 'name');
    final unit = (_optionalText(field, 'unit') ?? '').trim();
    final target = switch (_arg(field, 'target')) {
      null => null,
      final num v => TallyUnits.toBase(v.toDouble(), unit, UnitSystem.metric),
      _ => throw const _Refused('target is no number'),
    };
    final tallies = Tallies(this);
    return switch (_given(field, 'check') ? _arg(field, 'check') : false) {
      false => tallies.addField(
        note,
        name: name,
        unit: unit,
        target: target,
        rule: _ruleArg(field),
      ),
      true => tallies.addField(note, name: name, target: target, check: true),
      _ => throw const _Refused('check is no true or false'),
    };
  }

  /// Sets the bar length and the number of sets of the Tally of [note] as
  /// [args] give them; whether they gave any. `sets` as true or false, as
  /// the tools took it before (obf-1159), still counts: true as 2 unless
  /// it counts in sets already, false as 1.
  bool _setTally(String note, Object? args) {
    final tallies = Tallies(this);
    var set = false;
    if (_given(args, 'bar')) {
      final bar = switch (_arg(args, 'bar')) {
        final String bar => TallyPeriod.values.asNameMap()[bar],
        _ => null,
      };
      if (bar == null) {
        throw const _Refused('bar is no day, week, month or year');
      }
      tallies.setBar(note, bar);
      set = true;
    }
    if (_given(args, 'sets')) {
      final count = switch (_arg(args, 'sets')) {
        false => 1,
        true => switch (tallies.byNote(note)) {
          final tally? when tally.countsInSets => tally.sets,
          _ => 2,
        },
        final int n when n >= 1 && n <= TallyKeys.maxSets => n,
        _ => throw const _Refused('sets is no whole number from 1 to 99'),
      };
      tallies.setSets(note, count);
      set = true;
    }
    return set;
  }

  /// Sets the values [args] gives on the Person [note] (obf-1241): a
  /// value null or empty takes it off, one left out stays, a list given
  /// replaces the whole list.
  void _setPerson(String note, Object? args) {
    final persons = PersonNotes(this);
    for (final MapEntry(key: name, value: field) in _personLines.entries) {
      if (!_given(args, name)) continue;
      persons.setText(note, field, switch (_arg(args, name)) {
        null => null,
        final String value => value,
        _ => throw _Refused('$name is no text'),
      });
    }
    if (_given(args, 'birthday')) {
      switch (_arg(args, 'birthday')) {
        case null:
          persons.setBirthday(note, null);
        case final String value when value.trim().isEmpty:
          persons.setBirthday(note, null);
        case final String value:
          persons.setBirthday(
            note,
            Birthday.parse(value.trim()) ??
                (throw _Refused('no birthday: $value; YYYY-MM-DD or --MM-DD')),
          );
        case _:
          throw const _Refused('birthday is no text');
      }
    }
    // The objects of the list [name]; null when left out.
    List<Map<Object?, Object?>>? objects(String name) {
      if (!_given(args, name)) return null;
      return switch (_arg(args, name)) {
        null => const [],
        final List<Object?> all => [
          for (final item in all)
            item is Map<Object?, Object?>
                ? item
                : throw _Refused('$name needs objects'),
        ],
        _ => throw _Refused('$name needs a list'),
      };
    }

    String part(Map<Object?, Object?> o, String key) => switch (o[key]) {
      null => '',
      final String value => value,
      _ => throw _Refused('$key is no text'),
    };
    if (objects('phones') case final all?) {
      persons.setPhones(note, [
        for (final o in all)
          PersonPhone(label: part(o, 'label'), number: part(o, 'number')),
      ]);
    }
    if (objects('emails') case final all?) {
      persons.setEmails(note, [
        for (final o in all)
          PersonEmail(label: part(o, 'label'), address: part(o, 'address')),
      ]);
    }
    if (objects('addresses') case final all?) {
      persons.setAddresses(note, [
        for (final o in all)
          PersonAddress(
            label: part(o, 'label'),
            street: part(o, 'street'),
            postalCode: part(o, 'postalCode'),
            locality: part(o, 'locality'),
            region: part(o, 'region'),
            country: part(o, 'country'),
          ),
      ]);
    }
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
