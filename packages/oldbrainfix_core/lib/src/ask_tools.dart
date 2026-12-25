import 'dart:convert';

import 'package:meta/meta.dart';

import 'account_categories.dart';
import 'account_notes.dart';
import 'account_statements.dart';
import 'ask_changes.dart';
import 'ask_guide.dart';
import 'axt.dart';
import 'checklists.dart';
import 'entry.dart';
import 'frogs.dart';
import 'imports.dart';
import 'logins.dart';
import 'markdown.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'packs.dart';
import 'person_notes.dart';
import 'person_settings.dart';
import 'places.dart';
import 'relations.dart';
import 'routine_pauses.dart';
import 'routines.dart';
import 'schedule.dart';
import 'search.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'shopping_lists.dart';
import 'store.dart';
import 'tag_tree.dart';
import 'tallies.dart';
import 'tally_units.dart';
import 'text_boxes.dart';
import 'text_format.dart';

/// The tools the model of Ask calls (#267, ADR 0051, 0058, 0063), the
/// twin of the desktop core's `ai_tools.rs`: finding Notes and what is
/// new, reading one Note in full with its Sections, Transcripts, Photo
/// Texts, Attachment Texts, Capture Context, Boxes and what kind it is
/// with its parts, the Areas and Topics, the tags, and the Routines and
/// Reminders with their check-offs. Of a Login they read its username
/// and addresses, never its password, one-time code or passkeys (ADR
/// 0064). They only read: no tool writes
/// anything, and every one runs as the AI sees the store
/// ([Store.forAi]), so what is Hidden from AI does not exist. The same
/// names, schemas, descriptions and outputs, byte for byte, as the
/// desktop core's, so the phone's model searches and reads the Notes as
/// the desktop's does.

/// The most characters of an Attachment Text `read_note` hands out;
/// `read_attachment_text` reads the rest (ADR 0047).
const attachmentTextChars = 4000;

/// The characters `read_attachment_text` hands out unless asked for
/// fewer, and the most it hands out at once.
const attachmentReadChars = 20000;
const attachmentReadMax = 50000;

/// The Capture Context fields of a Note, as the phone writes them.
const _contextFields = [
  'location',
  'sourcePackage',
  'sourceLabel',
  'calendar',
  'bluetooth',
];

/// The answer to one tool call: its text, and [isError] when the tool
/// did nothing, the text saying why.
class AskToolOutput {
  final List<String> content;
  final bool isError;

  const AskToolOutput(this.content, {this.isError = false});

  /// [value] as JSON, the keys of every object in it sorted, no spaces:
  /// the bytes the desktop core hands out for the same value.
  factory AskToolOutput.json(Object? value) =>
      AskToolOutput([jsonEncode(sortedJson(value))]);

  factory AskToolOutput.failed(String why) =>
      AskToolOutput([why], isError: true);

  /// Its text, the parts a line apart.
  String get text => content.join('\n');

  @override
  bool operator ==(Object other) =>
      other is AskToolOutput && other.isError == isError && other.text == text;

  @override
  int get hashCode => Object.hash(text, isError);

  @override
  String toString() => 'AskToolOutput(${isError ? 'error ' : ''}$text)';
}

/// Why a tool did nothing, as its output says it.
class _Invalid implements Exception {
  final String why;
  const _Invalid(this.why);
}

/// A tool as the provider is told of it.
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

Map<String, Object?> _integer(String description) => {
  'description': description,
  'type': 'integer',
};

/// The day range of a tool that reads the user's own data.
Map<String, Object?> _rangeProperties(Map<String, Object?> extra) => {
  'from': _string(
    "Only from this day on, YYYY-MM-DD, on this computer's clock",
  ),
  'until': _string('Only up to this day, YYYY-MM-DD, that day included'),
  ...extra,
};

/// The tools Ask offers its model (#267, ADR 0051, 0058): finding and
/// reading Notes, what is new, the Areas, Topics, tags and Routines with
/// their check-offs, the Notes by title (obf-1224), a Tally's entries
/// (obf-1225), an Account's Transactions (obf-1245), the user guide
/// (obf-1223) and its compendium (obf-1336). Every one only reads. No tool hands out every Note's text at once, nor a photo: only
/// what the model finds and reads is sent. Its `list_notes` is not the
/// desktop's AI port's, which hands out the text: it gives titles, kinds,
/// places and times only.
const askToolNames = [
  'read_note',
  'read_attachment_text',
  'list_places',
  'list_tags',
  'find_notes',
  'list_new',
  'list_notes',
  'list_routines',
  'read_check_offs',
  'read_tally_entries',
  'read_transactions',
  'read_guide',
  'read_compendium',
];

/// The tools of [askToolNames], in that order, with their input schemas.
List<Map<String, Object?>> askTools() {
  Map<String, Object?> id(String what) => _string('The id of the $what');
  return [
    _tool(
      'read_note',
      "Reads one Note in full: its text and its format (textFormat: plain, markdown for formatted text, or code for a text shown as written in a fixed-width font) with a Code text's language (codeLanguage: the scope of the grammar it is coloured by, such as source.rust, or null), Sections, Transcripts of its recordings, Photo Texts, photos, attached files (attachments: each file's hash, name, media type, size, pages when counted, and its Attachment Text, the text read out of it, cut after 4000 characters with its whole length in textLength; textState says read, empty when none was found, waiting while it is still to be read, fromComputer while the user's computer is still to read it, removed when the user removed it, or none for a kind of file without text; fileRemoved marks a file the user removed while its text stays), Capture Context, Boxes, Routines and Reminders with each Session's pool, count and picking rule, and its kind with its parts: for every kind but a plain Note its name (the text's first line, shown as its title) and description (the rest of the text, shown small under the name), a Tally's fields, a Session's setup (its pool, count, weekday counts and picking rule) with the Routines that run it, the Lines of a Checklist or Shopping List (on a Shopping List also those checked Once today, marked gone, as they stay struck through on the Agenda for the day), how a Shopping List or a Checklist without a Routine shows on the user's own Agenda (agenda: off, count or lines), a Login's username and addresses (web addresses and domains, apps as androidapp:// and their package) with whether it holds a password, a one-time code and a passkey, which are never read here, a Person's name parts (prefix, givenName, middleName, familyName, suffix; its display name is the name), birthday (YYYY-MM-DD, or --MM-DD without a year), phones, emails and postal addresses, each with its label, company, role, website and whether it has a picture (hasPhoto), an Account's currency, balance and how many transactions it holds (read_transactions reads them), its IBAN without spaces (iban; ibanValid false when its check fails, null without an IBAN), BIC, holder, and whether it is the user's own (mine: false for someone else's bank account, kept on their Person and left out of Finances), and its payment card (card, null without one: the last four digits of its number (last4) and whether the number passes its check (luhnValid), its expiry month (expiry, YYYY-MM) and whether it has passed (expired), the name on it (nameOnCard) and whether it holds a security code (hasCode); the whole number and the code are never read here), and its Frogs. Its Relations to other Notes (relations): each with its id, its kind (axt.related, oldbrainfix.part_of, oldbrainfix.about, oldbrainfix.met, oldbrainfix.follows, oldbrainfix.holds, or another app's kind, kept by its name), its note, the other Note's id (other) and title, and holds: true when this Note is the one holding the Relation, whatever its kind, so it reads from this Note to the other (this Note is part of, about, met or follows the other, or, for oldbrainfix.holds, is a Person holding the other, a bank account), false when the other Note holds it and it reads from the other to this one. Its parts (parts): the ids of the Notes that are part of it, each holding an oldbrainfix.part_of Relation to it, in the order it shows them below itself as one document. A Note copied from a Pack another person sent, kept with its \"From\" badge, names that person under from. A Note an Import made names under importedFrom the path of its file inside the folder or export imported (path) and the Area that Import made (importArea), where a second Import of the same source adds only what is missing; it cannot be changed here. A Note taken from an AXT file another app or one of the user's Devices wrote names under axtFrom the key of the app that signed it (sender, hexadecimal), the record's id, its type and the version taken; it cannot be changed here.",
      {'id': id('Note')},
      ['id'],
    ),
    _tool(
      'read_attachment_text',
      "Reads the Attachment Text of one file attached to a Note, the text read out of it, from a character on: for a text read_note cuts. The file's bytes are never handed out.",
      {
        'file': _string("The file's hash, as read_note lists it"),
        'from': _integer(
          "The character to start at, counted from 0; 0 when left out",
        ),
        'note': id('Note'),
        'size': _integer(
          "How many characters, 20000 when left out, at most 50000",
        ),
      },
      ['note', 'file'],
    ),
    _tool(
      'list_places',
      "Lists the Areas in the person's own order, a setting of the person kept on all of their own Devices that cannot be changed here (Areas missing from it, such as new ones, come last by name), with their Topics, and whether each Area is shared and what this Device may do there.",
      {},
      [],
    ),
    _tool(
      'list_tags',
      "Lists the tags written in the Notes, words with # in front such as #garten, nested by a / as in #life/health/back, by their levels: each with its name and whole tag as written most often, how many Notes hold it or a tag under it, and the tags under it. Only Notes neither in the trash nor merged count, with their Sections; a tag in code, in a link's address or in a Code text is none. find_notes with a tag as a word finds the Notes holding it or a tag under it.",
      {},
      [],
    ),
    _tool(
      'find_notes',
      "Finds Notes by words, for asking about them (#267): each word is searched in the text, Sections, Transcripts, Photo Texts, attached files' names and Attachment Texts, Tally entries' lines, list Lines, a Login's username and addresses, never its password, and a Person's names, company, emails and phone numbers, and an Account's IBAN, with or without its spaces, and the last four digits of its card's number, never the whole number nor the card's code, and its transactions' payees and texts, ignoring case, and the Notes holding most of the words come first, then the newest. Each Note found names its id, title (its name as the app shows it), capture time, Area or Topic, the words it holds and a short excerpt of its text; read_note reads it in full. Search again with other words, synonyms and spellings when little is found. Neither the trash nor merged Notes count.",
      {
        'limit': _integer(
          "How many Notes at most, 20 when left out, at most 50",
        ),
        'place': _string(
          "Only the Notes in this Area or Topic (an Area's Topics included)",
        ),
        'words': {
          'description':
              "The words or phrases to look for; a phrase is found as written",
          'items': {'type': 'string'},
          'type': 'array',
        },
      },
      ['words'],
    ),
    _tool(
      'list_new',
      "Lists what is new since a time (#267): the Notes captured since then and those given an Amend or a merged Note since then, newest first, each with its id, title (its name as the app shows it), capture time, when it was last amended, its Area or Topic or that it is Unsorted, and a short excerpt of its text; read_note reads it in full. Neither the trash nor merged Notes count.",
      {
        'limit': _integer(
          "How many Notes at most, 50 when left out, at most 200",
        ),
        'since': _string(
          "From when: a day, YYYY-MM-DD, on this computer's clock, or a time, ISO 8601 such as 2026-11-07T09:30:00Z",
        ),
      },
      ['since'],
    ),
    _tool(
      'list_notes',
      "Lists Notes by title, without their text: all of them, those in one Area or Topic, or the Unsorted ones, newest capture first. Each names its id, title (its name as the app shows it), kind (plain, checklist, shoppingList, tally, session, login, person or account), capture time, when it last changed after its capture (changed: its text edited, or an Amend or a merged Note added; null while never), its Area and Topic, each with its id and name, or that it is Unsorted. found counts them all; from and limit page through them. read_note reads one in full. Neither the trash nor merged Notes count.",
      {
        'from': _integer(
          "The Note to start at, counted from 0 in the order listed; 0 when left out",
        ),
        'limit': _integer(
          "How many Notes at most, 50 when left out, at most 200",
        ),
        'place': _string(
          "Only the Notes in this Area or Topic (an Area's Topics included), by its id as list_places gives it",
        ),
        'unsorted': {
          'description': 'Only the Unsorted Notes, those nobody has processed yet; place is then left out',
          'type': 'boolean',
        },
      },
      [],
    ),
    _tool(
      'list_routines',
      "Lists the Routines and Reminders, of one Note or all, each Session with its pool, count and picking rule; those in the trash on request.",
      {
        'note': _string('Only those spawned from this Note'),
        'trash': {
          'description': 'Those in the trash instead',
          'type': 'boolean',
        },
      },
      [],
    ),
    _tool(
      'read_check_offs',
      "Reads the check-offs of Routines and Reminders, of one, of those of a Note, or all: each Occurrence checked off, with its day and when it was checked off. The range goes by the Occurrence's day.",
      _rangeProperties({
        'note': _string('Only those spawned from this Note'),
        'routine': _string('Only this Routine'),
      }),
      [],
    ),
    _tool(
      'read_tally_entries',
      "Reads the entries of a Tally, newest first, everyone's, the latest 200 at most (found counts them all), only those of a range of days when one is given: when each counts for and its day, what it counts for each field in the field's unit (a number field its rule over the entry's sets, a Check field 1 when ticked), its sets, each a row across the number fields, and its line of text. The range goes by the entry's day.",
      _rangeProperties({'note': id('Note of the Tally')}),
      ['note'],
    ),
    _tool(
      'read_transactions',
      _transactionsDescription,
      _rangeProperties({
        'note': id('Note of the Account'),
        'search': _string(_transactionsSearch),
      }),
      ['note'],
    ),
    _tool(
      'read_guide',
      "Reads the user guide, for a question about the app itself. Without a page it lists the pages by name and title; with a page it gives its boxes, each with its heading, link and purpose; with a page and a box that box's steps. In the language of the app.",
      {
        'box': _string("A box's name, after # in its link"),
        'page': _string("A page's name, such as getting-started"),
      },
      [],
    ),
    _tool(
      'read_compendium',
      'Reads the details of a box of the guide, with examples, for when the box read_guide gave does not answer the question in enough detail. In the language of the app.',
      {
        'box': _string('The box, as read_guide took it'),
        'page': _string('The page, as read_guide took it'),
      },
      ['page', 'box'],
    ),
  ];
}

/// How many Notes `find_notes` and `list_new` give when not told, and at
/// most (#267).
const _findLimit = 20;
const _findMax = 50;
const _newLimit = 50;
const _newMax = 200;

/// How many Notes `list_notes` gives when not told, and at most
/// (obf-1224).
const _listLimit = 50;
const _listMax = 200;

/// How many entries `read_tally_entries` gives at most, the latest
/// (obf-1225).
const _tallyEntriesMax = 200;

/// How many Transactions `read_transactions` gives at most, the latest
/// (obf-1245).
const _transactionsMax = 200;

/// What `read_transactions` does, as the desktop core's AI port says it
/// too (obf-1245, ADR 0078).
const _transactionsDescription =
    "Reads the transactions of an Account (a household book), newest first, everyone's, the latest 200 at most (found counts them all), only those of a range of days when one is given: each with its day, amount in the Account's currency (money out negative), payee, category by its name (transfer: true for money moved between the user's own Accounts) and text. Beside them the Account's currency and balance, and for each month of the range its income, spending and the sum of each category, reckoned for you. The range goes by the transaction's day. When the user lets the AI read bank details, each also has its details: the further columns of the bank's statement, each with its name and value.";

/// What `read_transactions`' `search` takes, as the desktop core's AI
/// port says it too (obf-1362, ADR 0090).
const _transactionsSearch =
    "Only the transactions holding every word of this in their payee, text, category, amount (such as 42.50) or, when the user lets the AI read bank details, reference and details, ignoring case";

/// The characters of a title and an excerpt the asking tools give.
const _titleChars = 100;
const _excerptChars = 240;

const _checklist = 'checklist';
const _shoppingList = 'shoppingList';
const _session = 'session';
const _login = 'login';
const _person = 'person';
const _account = 'account';

/// The value under [key] of the arguments [args], when they are an
/// object.
Object? _arg(Object? args, String key) => args is Map ? args[key] : null;

String _textArg(Object? args, String key) => switch (_arg(args, key)) {
  final String text => text,
  _ => throw _Invalid('$key is missing'),
};

String? _optionalText(Object? args, String key) => switch (_arg(args, key)) {
  final String text => text,
  _ => null,
};

/// A whole number of zero or more under [key], as the desktop core reads
/// one; null for none or any other value.
int? _count(Object? args, String key) => switch (_arg(args, key)) {
  final int n when n >= 0 => n,
  _ => null,
};

/// The `limit` asked for, [fallback] when left out, from 1 to [most].
int _limitArg(Object? args, int fallback, int most) =>
    (_count(args, 'limit') ?? fallback).clamp(1, most);

/// The strings under [key], which must be given.
List<String> _stringsArg(Object? args, String key) {
  final list = _arg(args, key);
  if (list is! List) throw _Invalid('$key is missing');
  return [
    for (final v in list)
      if (v is String)
        v
      else
        throw _Invalid('$key holds no text: ${jsonEncode(sortedJson(v))}'),
  ];
}

/// Whether [c] is white space as the desktop core reads it (Unicode
/// White_Space, Rust's `char::is_whitespace`).
bool _isSpace(int c) =>
    (c >= 0x09 && c <= 0x0D) ||
    c == 0x20 ||
    c == 0x85 ||
    c == 0xA0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000;

/// [text] without white space at its ends ([_isSpace]).
String _trimmed(String text) {
  final runes = text.runes.toList();
  var start = 0;
  var end = runes.length;
  while (start < end && _isSpace(runes[start])) {
    start++;
  }
  while (end > start && _isSpace(runes[end - 1])) {
    end--;
  }
  return String.fromCharCodes(runes.sublist(start, end));
}

/// The words of [text] between white space ([_isSpace]).
List<String> _words(String text) {
  final out = <String>[];
  final word = <int>[];
  for (final c in text.runes) {
    if (_isSpace(c)) {
      if (word.isNotEmpty) out.add(String.fromCharCodes(word));
      word.clear();
    } else {
      word.add(c);
    }
  }
  if (word.isNotEmpty) out.add(String.fromCharCodes(word));
  return out;
}

/// The lines of [text], each without a `\r` before its line break, none
/// after a last line break.
List<String> _lines(String text) {
  final out = text.split('\n');
  if (out.last.isEmpty) out.removeLast();
  return [
    for (final l in out) l.endsWith('\r') ? l.substring(0, l.length - 1) : l,
  ];
}

/// The text of [note] as it reads: a formatted text without its marks.
String _readsAs(Note note) => note.textFormat == TextFormats.markdown
    ? Markdown.plain(note.text)
    : note.text;

/// The first [most] characters of [text], "…" after them when cut.
String _cutTo(String text, int most) {
  final runes = text.runes.toList();
  if (runes.length <= most) return text;
  return '${String.fromCharCodes(runes.take(most))}…';
}

/// An instant as both cores write one: in UTC, milliseconds always,
/// microseconds only when there are any.
String _iso(DateTime at) => at.toUtc().toIso8601String();

/// The title the AI tools give [note]: its name as the app shows it
/// (obf-1364), the first line of [Note.shownName], past the header of an
/// Extracted text block. Without words, the English word the app shows
/// there, as its `wordlessTitle` picks it by [Note.wordless], since the
/// cores name built-in things by their English word (ADR 0079): "Photo",
/// "Voice recording", a file by its name ([Note.wordlessName]) or
/// "Attachment" when it has none, "Checklist", "Shopping List", "Login",
/// "Person", "Account" for an Account, as its card names one without a
/// name (obf-1245), "Tally" and "Session" (obf-1389), and "Plain Note"
/// for a Note that holds nothing (obf-1395). As the desktop core's
/// `note_title`.
String _noteTitle(Note note) {
  for (final line in _lines(note.shownName)) {
    final trimmed = _trimmed(line);
    if (trimmed.isNotEmpty) return trimmed;
  }
  return switch (note.wordless) {
    Wordless.photo => 'Photo',
    Wordless.voiceRecording => 'Voice recording',
    Wordless.file => switch (note.wordlessName) {
      '' => 'Attachment',
      final name => name,
    },
    Wordless.checklist => 'Checklist',
    Wordless.shoppingList => 'Shopping List',
    Wordless.login => 'Login',
    Wordless.person => 'Person',
    Wordless.account => 'Account',
    Wordless.tally => 'Tally',
    Wordless.session => 'Session',
    Wordless.plain => 'Plain Note',
  };
}

/// A Note as the asking tools list it (#267): its id, title
/// ([_noteTitle], obf-1364), capture time and where it is filed, without
/// its text.
Map<String, Object?> _foundJson(Note note) => {
  'captured': _iso(note.captured),
  'id': note.id,
  'place': note.place,
  'title': _cutTo(_noteTitle(note), _titleChars),
  'unsorted': note.isUnsorted,
};

/// The lower case of the one character [c], its first character where
/// it lowers to more.
int _lowerRune(int c) => String.fromCharCode(c).toLowerCase().runes.first;

/// A short part of the text of [note]: around the first place it holds
/// [word], ignoring case, else its start; on one line.
String _excerpt(Note note, String? word) {
  final chars = _words(_readsAs(note)).join(' ').runes.toList();
  final lower = [for (final c in chars) _lowerRune(c)];
  var at = 0;
  final wanted = word?.toLowerCase().runes.toList() ?? const <int>[];
  if (wanted.isNotEmpty) {
    for (var i = 0; i + wanted.length <= lower.length; i++) {
      var holds = true;
      for (var j = 0; j < wanted.length; j++) {
        if (lower[i + j] != wanted[j]) {
          holds = false;
          break;
        }
      }
      if (holds) {
        at = i;
        break;
      }
    }
  }
  final start = at - _excerptChars ~/ 4 < 0 ? 0 : at - _excerptChars ~/ 4;
  final part = String.fromCharCodes(chars.skip(start).take(_excerptChars));
  final out = StringBuffer(start > 0 ? '…$part' : part);
  if (start + _excerptChars < chars.length) out.write('…');
  return out.toString();
}

/// What a Note is besides its text: `plain`, `checklist`,
/// `shoppingList`, `tally`, `session`, `login` or `person` (a Note is one of
/// them), its open Frog, and the Routines that run its Session.
typedef _NoteKind = ({String kind, String? frog, List<String> sessions});

/// The Tallies, open Frogs and Sessions, read once for many Notes.
typedef _Kinds = ({
  Set<String> tallies,
  Map<String, String> frogs,
  Map<String, List<String>> sessions,
});

/// The days an answer is narrowed to, both included.
class _Range {
  final Day? from;
  final Day? until;

  const _Range(this.from, this.until);

  factory _Range.of(Object? args) {
    Day? day(String key) {
      final text = _optionalText(args, key);
      if (text == null) return null;
      return Day.tryParse(text) ??
          (throw _Invalid('$key is no day YYYY-MM-DD'));
    }

    final from = day('from');
    return _Range(from, day('until'));
  }

  bool holds(Day day) {
    final from = this.from;
    final until = this.until;
    return (from == null || day.compareTo(from) >= 0) &&
        (until == null || day <= until);
  }
}

/// The names of the units of a reappear time in the tools.
String _unitName(ReappearUnit unit) => switch (unit) {
  ReappearUnit.day => 'day',
  ReappearUnit.week => 'week',
  ReappearUnit.month => 'month',
  ReappearUnit.year => 'year',
};

/// A reappear time as the tools read it (#195): its kind, `none`, `once`
/// or `after`, and for `after` its count and unit.
Map<String, Object?> _reappearJson(Reappear reappear) {
  if (reappear.isOnce) return {'kind': 'once'};
  final unit = reappear.unit;
  if (unit == null) return {'kind': 'none'};
  return {'count': reappear.count, 'kind': 'after', 'unit': _unitName(unit)};
}

/// The setup of a Session as a tool hands it out, with the Routines that
/// run it when [routines] holds them.
Map<String, Object?> _setupJson(SessionSetup setup, List<String>? routines) {
  final days = setup.counts.keys.toList()..sort();
  return {
    'count': setup.count,
    'picking': setup.rule.name,
    'pool': setup.pool,
    'weekdayCounts': {for (final day in days) '$day': setup.counts[day]},
    'routines': ?routines,
  };
}

Map<String, Object?> _noteSummary(Note note, _NoteKind kind) => {
  'captured': _iso(note.captured),
  'frog': kind.frog,
  'id': note.id,
  'importance': note.importance.name,
  'kind': kind.kind,
  'mergedInto': note.mergedInto,
  'place': note.place,
  'sessions': kind.sessions,
  'text': note.text,
  'textFormat': note.textFormat,
  'codeLanguage': note.codeLanguage,
  'trashed': note.isTrashed,
  'unsorted': note.isUnsorted,
};

/// A Tally's fields, each target in the field's unit.
Map<String, Object?> _tallyJson(Tally tally) => {
  'bar': tally.bar.name,
  'fields': [
    for (final f in tally.fields)
      {
        'check': f.check,
        'countsSets': f.multiplies != null,
        'hasEntries': f.hasEntries,
        'id': f.id,
        'name': f.name,
        'removed': f.hidden,
        'rule': f.rule.name,
        'target': switch (f.target) {
          final t? => TallyUnits.fromBase(t, f.unit, UnitSystem.metric),
          null => null,
        },
        'unit': f.unit,
      },
  ],
  'sets': tally.sets,
};

/// The Boxes of a text, each with its state and its latest tick.
List<Map<String, Object?>> _boxesJson(List<ShownBox> boxes) => [
  for (final b in boxes)
    {
      'id': b.id,
      'state': b.state.name,
      'ticked': switch (b.last) {
        final tick? => _iso(tick.at),
        null => null,
      },
    },
];

/// The attached [files] and those [removed] while their texts stay, with
/// their Attachment Texts cut after [attachmentTextChars], as `read_note`
/// hands them out: never their bytes.
List<Map<String, Object?>> _attachmentsJson(
  List<Attachment> files,
  List<Attachment> removed,
  Map<String, String> texts,
  List<String> removedTexts,
) => [
  for (final (a, gone) in [
    for (final a in files) (a, false),
    for (final a in removed) (a, true),
  ])
    _attachmentJson(a, gone, texts[a.hash], removedTexts.contains(a.hash)),
];

Map<String, Object?> _attachmentJson(
  Attachment a,
  bool gone,
  String? text,
  bool textRemoved,
) {
  final String state;
  if (textRemoved) {
    state = 'removed';
  } else if (text != null) {
    state = text.isEmpty ? 'empty' : 'read';
  } else if (!a.kind.hasText) {
    state = 'none';
  } else {
    state = a.computer ? 'fromComputer' : 'waiting';
  }
  return {
    'file': a.hash,
    'fileRemoved': gone,
    'name': a.name,
    'pages': a.pages,
    'size': a.size,
    'text': text == null
        ? null
        : String.fromCharCodes(text.runes.take(attachmentTextChars)),
    'textLength': text?.runes.length,
    'textState': state,
    'type': a.mediaType,
  };
}

/// The texts of [map] by their hashes, the hash under [key], in the
/// order of the hashes.
List<Map<String, Object?>> _textsOf(Map<String, String> map, String key) {
  final hashes = map.keys.toList()..sort(_byBytes);
  return [
    for (final hash in hashes) {key: hash, 'text': map[hash]},
  ];
}

/// [a] against [b] by their UTF-8 bytes, as the desktop core orders
/// text.
int _byBytes(String a, String b) {
  final x = utf8.encode(a);
  final y = utf8.encode(b);
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return x.length.compareTo(y.length);
}

Map<String, Object?> _routineJson(Routine routine) {
  final schedule = routine.schedule;
  return {
    'escalation': routine.escalation,
    'id': routine.id,
    'note': routine.noteId,
    'reminder': routine.isReminder,
    'renagMinutes': routine.renag?.inMinutes,
    'rule': schedule.rule?.format(),
    // Its Ring's shipped sound, null for the Device's own (obf-1256), and
    // `own` for a sound of one's own, never its hash, name or bytes
    // (obf-1258).
    'sound': routine.ownSound == null ? routine.sound : 'own',
    'start': '${schedule.start}',
    'times': [for (final t in schedule.times) '$t'],
    'trashed': routine.isTrashed,
  };
}

/// Since when a Note counts as new, as `list_new` reads `since`: a day on
/// [wall], from its start, or an instant as RFC 3339 writes it.
class _Since {
  final String text;
  final WallClock wall;
  late final Day? _day = Day.tryParse(text);
  DateTime? _time;

  _Since(this.text, this.wall);

  bool holds(DateTime at) {
    if (_day case final day?) {
      return Day.of(wall(at.toUtc())).compareTo(day) >= 0;
    }
    final time = _time ??=
        _rfc3339(text) ??
        (throw const _Invalid('since is no day YYYY-MM-DD nor ISO 8601 time'));
    return !at.isBefore(time);
  }

  /// [text] as an instant, as RFC 3339 writes one: a date, `T` or a
  /// space, a time with seconds, and `Z` or an offset; null for any
  /// other text.
  static DateTime? _rfc3339(String text) {
    final match = RegExp(
      r'^(\d{4}-\d{2}-\d{2})[Tt ](\d{2}:\d{2}:\d{2}(?:\.\d+)?)([Zz]|[+-]\d{2}:\d{2})$',
    ).firstMatch(text);
    if (match == null) return null;
    final zone = match[3]?.toUpperCase() ?? 'Z';
    return DateTime.tryParse('${match[1]}T${match[2]}$zone')?.toUtc();
  }
}

/// The tools of Ask, answered on this Device (#267, ADR 0063).
extension AskTools on Store {
  /// Answers the call of the tool [name] ([askToolNames]) with [args],
  /// the arguments as the model sent them, read from JSON (#267, ADR
  /// 0051, 0058, 0063), as the AI sees the store ([forAi]): what is
  /// Hidden from AI does not exist. [wall] is this Device's clock, for
  /// the days of what is new and of the check-offs, and for a Shopping
  /// List's struck Lines. `read_guide` and `read_compendium` read the
  /// guide in [language], the app's, English where the guide has none
  /// (obf-1223, obf-1336). A tool
  /// there is none of, or one that fails, says why in an output marked as
  /// an error. While the user lets Ask change the Notes ([mayChange],
  /// obf-1288), a change tool ([askChangeToolNames]) drafts its change
  /// into the AI Task ([AskChanges.askChange]); else it is a tool there is
  /// none of, and nothing is written.
  AskToolOutput askTool(
    String name,
    Object? args,
    WallClock wall, {
    String language = 'en',
    bool mayChange = false,
    List<String>? read,
  }) {
    if (mayChange && askChangeToolNames.contains(name)) {
      return askChange(name, args, wall: wall, read: read);
    }
    if (!askToolNames.contains(name)) {
      return AskToolOutput.failed('no tool $name');
    }
    // The guide is none of the user's data.
    if (name == 'read_guide') return readGuide(args, language);
    if (name == 'read_compendium') return readCompendium(args, language);
    try {
      // What is Hidden from AI does not exist for it (#267, ADR 0049).
      return forAi(() => _aiRead(name, args, wall));
    } on _Invalid catch (e) {
      return AskToolOutput.failed(e.why);
    } on Exception catch (e) {
      return AskToolOutput.failed('$e');
    }
  }

  /// The kind `read_note` names for the Note [note] (`plain`,
  /// `checklist`, `tally`, `login`, …), for the change tools of Ask
  /// (obf-1288).
  @internal
  String askKindOf(Note note) => _kindOf(_kinds(), note).kind;

  /// The Tallies, open Frogs and Sessions, by their Notes.
  _Kinds _kinds() {
    final tallies = {for (final t in Tallies(this).all()) t.noteId};
    final frogsOf = Frogs(this);
    final frogs = <String, String>{};
    for (final frog in frogsOf.open()) {
      if (frogsOf.note(frog) case final note?) frogs[note.id] = frog.id;
    }
    final sessions = <String, List<String>>{};
    for (final session in Sessions(this).all()) {
      (sessions[session.routine.noteId] ??= []).add(session.routine.id);
    }
    return (tallies: tallies, frogs: frogs, sessions: sessions);
  }

  /// What the Note [note] is, by [kinds].
  _NoteKind _kindOf(_Kinds kinds, Note note) {
    final tally =
        kinds.tallies.contains(note.id) ||
        (note.isTrashed && Tallies(this).isTally(note.id));
    final String kind;
    if (tally) {
      kind = 'tally';
    } else if (Sessions(this).isSessionNote(note.id)) {
      kind = _session;
    } else {
      kind = _listOf(note.id) ?? 'plain';
    }
    return (
      kind: kind,
      frog: kinds.frogs[note.id],
      sessions: kinds.sessions[note.id] ?? const [],
    );
  }

  /// The list, the Login, the Person or the Account the Note [noteId] is
  /// by its kind: `checklist`, `shoppingList`, `login`, `person`,
  /// `account`, or null for none.
  String? _listOf(String noteId) =>
      switch (parseListKind(current(noteId, ChecklistKeys.kind))?.list) {
        ChecklistKeys.checklist => _checklist,
        ShoppingKeys.shopping => _shoppingList,
        LoginKeys.login => _login,
        PersonKeys.person => _person,
        AccountKeys.account => _account,
        _ => null,
      };

  /// A Routine or Reminder as a tool hands it out, a Session with its
  /// pool, count and picking rule, and while this person paused it, when
  /// it comes back on [wall] (obf-1378).
  Map<String, Object?> _routineValue(Routine routine, WallClock wall) {
    final out = _routineJson(routine);
    final routines = Routines(this);
    // The user's own Heads-ups (obf-1046), as they ring here.
    out['headsUpMinutes'] = routines.headsUps(routine.id);
    // Their own pause, only while it holds: read, never set (ADR 0091).
    if (routines.pauses.holding(routine, clock(), wall) case final pause?) {
      out['paused'] = true;
      if (pause.backOn case final day?) out['backOn'] = '$day';
    }
    if (Sessions(this).byId(routine.id) case final session?) {
      out['session'] = _setupJson(_seenSetup(session.setup), null);
    }
    return out;
  }

  /// [setup] as the AI sees it: its pool without the Tallies Hidden from
  /// AI (#267).
  SessionSetup _seenSetup(SessionSetup setup) => SessionSetup(
    noteId: setup.noteId,
    pool: [
      for (final id in setup.pool)
        if (!aiHides(id)) id,
    ],
    count: setup.count,
    counts: setup.counts,
    rule: setup.rule,
    heldBy: setup.heldBy,
  );

  List<Map<String, Object?>> _routinesValue(
    List<Routine> routines,
    WallClock wall,
  ) => [for (final r in routines) _routineValue(r, wall)];

  /// The Lines of the Note [noteId], when it is a Checklist or Shopping
  /// List.
  List<Map<String, Object?>>? _linesValue(String noteId, WallClock wall) {
    switch (_listOf(noteId)) {
      case _checklist:
        final list = Checklists(this).byNote(noteId);
        if (list == null) return null;
        return [
          for (final l in list.lines)
            {
              'checked': l.checked,
              'checkedAt': switch (l.checkedAt) {
                final at? => _iso(at),
                null => null,
              },
              'group': l.parent,
              'id': l.id,
              'text': l.text,
            },
        ];
      case _shoppingList:
        final list = ShoppingLists(this).byNote(noteId, wall);
        if (list == null) return null;
        // A Line checked Once today stays struck on the Agenda for the
        // day (#276), so it shows here too.
        final today = Day.today(clock(), wall);
        return [
          for (final (l, gone) in [
            for (final l in list.lines) (l, false),
            for (final l in list.gone)
              if (l.checkedOn(today, wall)) (l, true),
          ])
            {
              'backOn': switch (l.backOn) {
                final day? => '$day',
                null => null,
              },
              'checkedAt': switch (l.checkedAt) {
                final at? => _iso(at),
                null => null,
              },
              'gone': gone,
              'id': l.id,
              'reappear': _reappearJson(l.reappear),
              'struck': l.struck || gone,
              'text': l.text,
            },
        ];
      default:
        return null;
    }
  }

  AskToolOutput _aiRead(String name, Object? args, WallClock wall) {
    final notes = Notes(this);
    switch (name) {
      case 'read_note':
        return AskToolOutput.json(_readNote(notes, _textArg(args, 'id'), wall));
      case 'read_attachment_text':
        final id = _textArg(args, 'note');
        final hash = _textArg(args, 'file');
        var text = notes.byId(id)?.attachmentTexts[hash];
        if (text == null) {
          for (final s in notes.sections(id)) {
            if (s.attachmentTexts[hash] case final held?) {
              text = held;
              break;
            }
          }
        }
        if (text == null) throw _Invalid('no Attachment Text $hash on $id');
        final runes = text.runes.toList();
        final total = runes.length;
        int count(String key, int fallback, int most) {
          final n = _count(args, key) ?? fallback;
          return n < most ? n : most;
        }

        final from = count('from', 0, total);
        final size = count('size', attachmentReadChars, attachmentReadMax);
        return AskToolOutput.json({
          'file': hash,
          'from': from,
          'text': String.fromCharCodes(runes.skip(from).take(size)),
          'total': total,
        });
      case 'list_places':
        final places = Places(this);
        return AskToolOutput.json([
          for (final area in areasInOrder())
            {
              'access': accessIn(area.id).name,
              'colour': area.colour,
              'icon': area.icon,
              'id': area.id,
              'name': area.name,
              'shared': isShared(area.id),
              'topics': [
                for (final t in places.topics(area.id))
                  {'icon': t.icon, 'id': t.id, 'name': t.name},
              ],
            },
        ]);
      case 'list_tags':
        Map<String, Object?> node(TagNode n) => {
          'children': [for (final c in n.children) node(c)],
          'name': n.name,
          'notes': n.notes,
          'tag': n.tag,
        };
        // Area Locks are not read here, as on the desktop: nothing is
        // closed.
        return AskToolOutput.json([
          for (final n in TagTree(this).tree()) node(n),
        ]);
      case 'find_notes':
        final words = [
          for (final w in _stringsArg(args, 'words'))
            if (_trimmed(w) case final word when word.isNotEmpty) word,
        ];
        if (words.isEmpty) throw const _Invalid('words holds no word');
        final place = _optionalText(args, 'place');
        final limit = _limitArg(args, _findLimit, _findMax);
        // A Transaction's bank details only while the person lets the AI
        // read them (obf-1362, ADR 0090).
        final search = Search(
          this,
          bankDetails: AccountStatements(this).aiReadsDetails,
        );
        // By id: the Note and the words it holds, in the order asked.
        final found = <String, (Note, List<String>)>{};
        for (final word in words) {
          for (final note in search.notes(word, within: place)) {
            (found[note.id] ??= (note, <String>[])).$2.add(word);
          }
        }
        final hits = found.values.toList()
          ..sort((a, b) {
            final byWords = b.$2.length.compareTo(a.$2.length);
            if (byWords != 0) return byWords;
            final byTime = b.$1.captured.compareTo(a.$1.captured);
            if (byTime != 0) return byTime;
            return _byBytes(a.$1.id, b.$1.id);
          });
        return AskToolOutput.json({
          'found': found.length,
          'notes': [
            for (final (note, held) in hits.take(limit))
              {
                ..._foundJson(note),
                'excerpt': _excerpt(note, held.firstOrNull),
                'words': held,
              },
          ],
        });
      case 'list_new':
        final since = _Since(_textArg(args, 'since'), wall);
        final limit = _limitArg(args, _newLimit, _newMax);
        final all = notes.all();
        final sections = notes.sectionsOf([for (final n in all) n.id]);
        final hits = <(DateTime, Note, DateTime?)>[];
        for (final note in all) {
          DateTime? latest;
          for (final s in sections[note.id] ?? const <Section>[]) {
            if (latest == null || s.created.isAfter(latest)) latest = s.created;
          }
          final amended = latest != null && since.holds(latest) ? latest : null;
          if (since.holds(note.captured) || amended != null) {
            final newest = amended != null && amended.isAfter(note.captured)
                ? amended
                : note.captured;
            hits.add((newest, note, amended));
          }
        }
        hits.sort((a, b) {
          final byTime = b.$1.compareTo(a.$1);
          return byTime != 0 ? byTime : _byBytes(a.$2.id, b.$2.id);
        });
        return AskToolOutput.json({
          'found': hits.length,
          'notes': [
            for (final (_, note, amended) in hits.take(limit))
              {
                ..._foundJson(note),
                'amended': amended == null ? null : _iso(amended),
                'excerpt': _excerpt(note, null),
              },
          ],
        });
      case 'list_notes':
        return AskToolOutput.json(_listNotes(notes, args));
      case 'list_routines':
        final routines = Routines(this);
        final trash = _arg(args, 'trash') == true;
        final note = _optionalText(args, 'note');
        final found = trash
            ? routines.trashed()
            : note != null
            ? routines.ofNote(note)
            : routines.all();
        return AskToolOutput.json(_routinesValue(found, wall));
      case 'read_check_offs':
        return AskToolOutput.json(_checkOffs(args));
      case 'read_tally_entries':
        return AskToolOutput.json(_tallyEntries(args, wall));
      case 'read_transactions':
        return AskToolOutput.json(_transactions(args));
      default:
        throw _Invalid('no tool $name');
    }
  }

  /// What `list_notes` hands out (obf-1224): the Notes chosen by [args],
  /// newest capture first, each with its title, kind, places and times,
  /// never its text; the kinds and times only of the page handed out.
  Map<String, Object?> _listNotes(Notes notes, Object? args) {
    final places = Places(this);
    // An empty place reads as left out, as a small model sends one.
    final place = switch (_optionalText(args, 'place')) {
      '' => null,
      final place => place,
    };
    final List<Note> found;
    if (_arg(args, 'unsorted') == true) {
      found = [...notes.unsorted()];
    } else if (place != null) {
      // Hidden from AI reads as none at all.
      if (places.areaById(place) == null && places.topicById(place) == null) {
        throw _Invalid('not an Area or Topic: $place');
      }
      found = [...notes.inside(place)];
    } else {
      found = [...notes.all()];
    }
    found.sort((a, b) {
      final byTime = b.captured.compareTo(a.captured);
      return byTime != 0 ? byTime : _byBytes(a.id, b.id);
    });
    final from = _count(args, 'from') ?? 0;
    final limit = _limitArg(args, _listLimit, _listMax);
    final page = found.skip(from).take(limit).toList();
    final sections = notes.sectionsOf([for (final n in page) n.id]);
    final kinds = _kinds();
    // Each place once: its Area and its Topic, each by id and name.
    final named = <String, (Object?, Object?)>{};
    Map<String, Object?>? area(String id) => switch (places.areaById(id)) {
      final a? => {'id': a.id, 'name': a.name},
      null => null,
    };
    (Object?, Object?) placeOf(String place) =>
        named[place] ??= switch (places.topicById(place)) {
          final topic? => (
            area(topic.areaId),
            {'id': topic.id, 'name': topic.name},
          ),
          null => (area(place), null),
        };
    final out = <Map<String, Object?>>[];
    for (final note in page) {
      final (inArea, inTopic) = switch (note.place) {
        final place? => placeOf(place),
        null => (null, null),
      };
      var changed = notes.textEdited(note.id);
      for (final s in sections[note.id] ?? const <Section>[]) {
        if (changed == null || s.created.isAfter(changed)) changed = s.created;
      }
      if (changed != null && !changed.isAfter(note.captured)) changed = null;
      out.add({
        ..._foundJson(note),
        'area': inArea,
        'changed': changed == null ? null : _iso(changed),
        'kind': _kindOf(kinds, note).kind,
        'topic': inTopic,
      });
    }
    return {'found': found.length, 'from': from, 'notes': out};
  }

  /// What `read_note` hands out of the Note [id].
  Map<String, Object?> _readNote(Notes notes, String id, WallClock wall) {
    final note = notes.byId(id);
    if (note == null) throw _Invalid('not a Note: $id');
    final fields = currentFields(id);
    final context = <String, Object?>{
      for (final key in _contextFields) key: ?fields[key],
    };
    final sections = [
      for (final s in notes.sections(id))
        {
          'captured': _iso(s.created),
          'editedBy': s.editedBy?.name,
          'id': s.id,
          'boxes': _boxesJson(s.boxes),
          'mayEdit': notes.mayEditSection(s.id),
          'modified': switch (s.modified) {
            final at? => _iso(at),
            null => null,
          },
          'attachments': _attachmentsJson(
            s.attachments,
            s.removedAttachments,
            s.attachmentTexts,
            s.removedAttachmentTexts,
          ),
          'photoTexts': _textsOf(s.photoTexts, 'photo'),
          'photos': s.photos,
          'text': s.text,
          'transcripts': _textsOf(s.transcripts, 'recording'),
        },
    ];
    final routines = _routinesValue(Routines(this).ofNote(id), wall);
    final frogs = [
      for (final f in Frogs(this).ofNote(id))
        {
          'eaten': switch (f.done) {
            final at? => _iso(at),
            null => null,
          },
          'id': f.id,
          'spawned': _iso(f.spawned),
        },
    ];
    final tally = switch (Tallies(this).byNote(id)) {
      final t? => _tallyJson(t),
      null => null,
    };
    final sessions = Sessions(this);
    final session = switch (sessions.setupOf(id)) {
      final setup? => _setupJson(_seenSetup(setup), [
        for (final s in sessions.ofNote(id)) s.id,
      ]),
      null => null,
    };
    final lines = _linesValue(id, wall);
    final shopping = ShoppingLists(this);
    final checklists = Checklists(this);
    final String? agenda;
    if (shopping.isShoppingList(id)) {
      agenda = shopping.onAgenda(id).code;
    } else if (checklists.mayShowOnAgenda(id)) {
      agenda = checklists.onAgenda(id).code;
    } else {
      agenda = null;
    }
    final kind = _kindOf(_kinds(), note);
    // The text of a Note of a kind is its name and its description
    // (#188); a plain Note's is its content.
    final plain = kind.kind == 'plain';
    final out = _noteSummary(note, kind);
    out['agenda'] = agenda;
    out['attachments'] = _attachmentsJson(
      note.attachments,
      note.removedAttachments,
      note.attachmentTexts,
      note.removedAttachmentTexts,
    );
    out['name'] = plain ? null : NoteKinds.name(note.text);
    out['description'] = plain ? null : NoteKinds.description(note.text);
    out['boxes'] = _boxesJson(note.boxes);
    out['captureContext'] = context;
    out['frogs'] = frogs;
    // The "From <name>" badge of a Note a Pack brought, only while it
    // has one (#164).
    if (packFrom(id) case final from?) out['from'] = from.name;
    // Where a Note an Import made came from (obf-1078); an Area hidden
    // from the AI goes unnamed.
    if (Imports(this).sourceOf(id) case final from?) {
      out['importedFrom'] = {
        'importArea': aiHides(from.areaId) ? null : from.areaId,
        'path': from.path,
      };
    }
    // Where a Note an AXT file brought came from (obf-1144), as the
    // user's own Devices wrote it; read only.
    if (AxtFiles(this).from(id) case final from?) {
      out['axtFrom'] = {
        'id': from.id,
        'sender': from.sender,
        'type': from.type,
        'version': from.version,
      };
    }
    out['lines'] = lines;
    // A Login's username and addresses, and only whether it holds its
    // secrets: never the password, the one-time code or a passkey
    // (obf-1195, ADR 0064).
    final login = kind.kind == _login ? Logins(this).byNote(id) : null;
    out['login'] = login == null
        ? null
        : {
            'addresses': login.addresses,
            'hasOneTimeCode': login.oneTimeCode != null,
            'hasPasskey': login.passkeys.isNotEmpty,
            'hasPassword': login.password != null,
            'username': login.username,
          };
    out['mayChange'] = mayChange(id);
    // Its parts in the order it shows them (obf-1238), as the AI sees
    // the Notes.
    out['parts'] = [for (final r in Relations(this).partsOf(id)) r.other.id];
    // A Person's fields (obf-1241, ADR 0075), its picture only as whether
    // it has one.
    final person = kind.kind == _person ? PersonNotes(this).byNote(id) : null;
    out['person'] = person == null ? null : _personJson(person);
    // An Account's currency, balance and how many Transactions it holds
    // (obf-1245, ADR 0078); read_transactions reads them. Its IBAN, BIC,
    // holder and whether it is the user's own, as a Person's phone
    // numbers are read, not behind "AI reads the bank details" (obf-1363,
    // ADR 0092).
    final accounts = AccountNotes(this);
    final account = kind.kind == _account ? accounts.byNote(id) : null;
    out['account'] = account == null
        ? null
        : {
            'balance': AccountNotes.formatAmount(
              accounts.balance(id),
              account.currency,
            ),
            'bic': account.bic,
            'card': _cardJson(account.card, () => Day.today(clock(), wall)),
            'currency': account.currency,
            'holder': account.holder,
            'iban': account.iban,
            'ibanValid': account.iban == null ? null : account.ibanValid,
            'mine': account.isMine,
            'transactions': accounts.transactions(id).length,
          };
    out['photoTexts'] = _textsOf(note.photoTexts, 'photo');
    out['photos'] = note.photos;
    // Its Relations both ways (obf-1237), as the AI sees the Notes: one
    // to a Note Hidden from AI is none.
    out['relations'] = [
      for (final r in Relations(this).of(id))
        {
          'holds': r.outgoing,
          'id': r.relation.id,
          'kind': r.relation.kind,
          'note': r.relation.note,
          'other': r.other.id,
          'title': _foundJson(r.other)['title'],
        },
    ];
    out['routines'] = routines;
    out['sections'] = sections;
    out['tally'] = tally;
    out['session'] = session;
    out['transcripts'] = _textsOf(note.transcripts, 'recording');
    return out;
  }

  /// The entries of the Tally asked for (obf-1225), as the desktop
  /// core's AI port reads them, everyone's, narrowed to the days of
  /// `from` and `until`, newest first: the latest [_tallyEntriesMax] of
  /// them, with how many there are.
  Map<String, Object?> _tallyEntries(Object? args, WallClock wall) {
    final range = _Range.of(args);
    final note = _textArg(args, 'note');
    final tallies = Tallies(this);
    final tally = tallies.byNote(note);
    if (tally == null) throw _Invalid('not a Tally: $note');
    double shown(double base, String unit) =>
        TallyUnits.fromBase(base, unit, UnitSystem.metric);
    final found = <(DateTime, Map<String, Object?>)>[];
    for (final entry in tallies.entries(note)) {
      final day = Day.today(entry.at, wall);
      if (!range.holds(day)) continue;
      found.add((
        entry.at,
        {
          'at': _iso(entry.at),
          'day': '$day',
          'id': entry.id,
          'line': entry.line,
          'sets': [
            for (final set in tally.setsOf(entry))
              {
                for (final f in tally.fields)
                  if (set[f.id] case final base?) f.id: shown(base, f.unit),
              },
          ],
          'values': [
            for (final f in tally.fields)
              if (tally.counted(entry, f.id) case final base?)
                {
                  'field': f.id,
                  'name': f.name,
                  'unit': f.unit,
                  'value': shown(base, f.unit),
                },
          ],
        },
      ));
    }
    // Newest first; those at the same time as listed.
    final order = [for (var i = 0; i < found.length; i++) i]
      ..sort((a, b) {
        final byTime = found[b].$1.compareTo(found[a].$1);
        return byTime != 0 ? byTime : a.compareTo(b);
      });
    return {
      'entries': [for (final i in order.take(_tallyEntriesMax)) found[i].$2],
      'found': found.length,
    };
  }

  /// The Transactions of the Account asked for (obf-1245, ADR 0078),
  /// everyone's, narrowed to the days of `from` and `until`, newest
  /// first: the latest [_transactionsMax] of them, with how many there
  /// are, the Account's currency and balance, and the months of the range
  /// reckoned here, as the desktop core's AI port reads them. Each
  /// category by the name shown, a built-in one by its English word
  /// (obf-1246, ADR 0079); none for none and for "Transfer". Each with
  /// its details while the user lets the AI read them (obf-1362, ADR
  /// 0090). With `search`, only those holding every word of it
  /// ([AccountNotes.transactionsMatching]), each category by its English
  /// word as handed out, the details searched only while the AI may read
  /// them; the months then reckon only those.
  Map<String, Object?> _transactions(Object? args) {
    final range = _Range.of(args);
    final note = _textArg(args, 'note');
    final accounts = AccountNotes(this);
    final account = accounts.byNote(note);
    if (account == null) throw _Invalid('not an Account: $note');
    final currency = account.currency;
    String amount(int minor) => AccountNotes.formatAmount(minor, currency);
    final categories = AccountCategories(this);
    String? named(String? category) =>
        category == null ||
            category.isEmpty ||
            category == AccountKeys.transferCategory
        ? null
        : categories.nameOf(category);
    final details = AccountStatements(this).aiReadsDetails;
    final found = [
      for (final t in accounts.transactionsMatching(
        note,
        _optionalText(args, 'search') ?? '',
        bankDetails: details,
      ))
        if (range.holds(t.date)) t,
    ];
    return {
      'balance': amount(accounts.balance(note)),
      'currency': currency,
      'found': found.length,
      'months': [
        for (final m in AccountNotes.monthsOf(found))
          {
            'categories': [
              for (final MapEntry(key: category, value: sum)
                  in m.categories.entries)
                {
                  'category': named(category),
                  'sum': amount(sum),
                  'transfer': category == AccountKeys.transferCategory,
                },
            ],
            'income': amount(m.income),
            'month': m.month,
            'spending': amount(m.spending),
          },
      ],
      'transactions': [
        for (final t in found.take(_transactionsMax))
          {
            'amount': amount(t.amount),
            'category': named(t.category),
            'date': '${t.date}',
            if (details)
              'details': [
                for (final (name, value) in t.details)
                  {'name': name, 'value': value},
              ],
            'id': t.id,
            'payee': t.payee,
            'text': t.text,
            'transfer': t.isTransfer,
          },
      ],
    };
  }

  /// The check-offs of the Routines and Reminders asked for, each with
  /// its date, narrowed to the days of `from` and `until`, newest first.
  List<Map<String, Object?>> _checkOffs(Object? args) {
    final range = _Range.of(args);
    final found = <(DateTime, Map<String, Object?>)>[];
    final routines = Routines(this);
    final routine = _optionalText(args, 'routine');
    final note = _optionalText(args, 'note');
    final List<Routine> all;
    if (routine != null) {
      all = [?routines.byId(routine)];
    } else if (note != null) {
      all = routines.ofNote(note);
    } else {
      all = routines.all();
    }
    for (final routine in all) {
      final keys = routine.done.keys.toList()..sort(_byBytes);
      for (final key in keys) {
        final occurrence = Occurrence.tryParse(key);
        final at = routine.done[key];
        if (occurrence == null || at == null) continue;
        if (!range.holds(occurrence.day)) continue;
        found.add((
          at,
          {
            'at': _iso(at),
            'day': '${occurrence.day}',
            'note': routine.noteId,
            'occurrence': key,
            'routine': routine.id,
          },
        ));
      }
    }
    // Newest first; those checked off at the same time as listed.
    final order = [for (var i = 0; i < found.length; i++) i]
      ..sort((a, b) {
        final byTime = found[b].$1.compareTo(found[a].$1);
        return byTime != 0 ? byTime : a.compareTo(b);
      });
    return [for (final i in order) found[i].$2];
  }
}

/// The payment card [card] of an Account as `read_note` hands it out
/// (obf-1379, ADR 0093), keys sorted: the last four digits of its number,
/// whether that passes the Luhn check, its expiry and whether it has
/// expired on [today], read only when it has one, the name on it and
/// only whether it holds a security code. Never the whole number nor the
/// code. Null for none.
Map<String, Object?>? _cardJson(AccountCard? card, Day Function() today) =>
    switch (card) {
      null => null,
      final c => {
        'expired': c.expiry == null ? null : c.isExpired(today()),
        'expiry': c.expiry,
        'hasCode': c.code != null,
        'last4': c.lastFour,
        'luhnValid': c.number == null ? null : c.luhnValid,
        'nameOnCard': c.nameOnCard,
      },
    };

/// The Person [person] as `read_note` hands it out (obf-1241, ADR 0075),
/// keys sorted, its picture only as whether it has one.
Map<String, Object?> _personJson(PersonNote person) => {
  'addresses': [
    for (final a in person.addresses)
      {
        'country': a.country,
        'label': a.label,
        'locality': a.locality,
        'postalCode': a.postalCode,
        'region': a.region,
        'street': a.street,
      },
  ],
  'birthday': person.birthday?.value,
  'company': person.company,
  'emails': [for (final e in person.emails) e.toJson()],
  'familyName': person.familyName,
  'givenName': person.givenName,
  'hasPhoto': person.photo != null,
  'middleName': person.middleName,
  'phones': [for (final p in person.phones) p.toJson()],
  'prefix': person.prefix,
  'role': person.role,
  'suffix': person.suffix,
  'website': person.website,
};
