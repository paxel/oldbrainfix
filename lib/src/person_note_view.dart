import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'app_links.dart';
import 'app_lock.dart';
import 'browser.dart';
import 'l10n.dart';
import 'line_editing.dart';
import 'login_view.dart';
import 'photo_views.dart';
import 'pictograms.dart';
import 'spotlight.dart';
import 'tally_view.dart';
import 'text_marks_view.dart';

/// A birthday in words (obf-1241): "3 May 1980", "3 May" without its
/// year; "3. Mai 1980" in German.
String personBirthdayText(AppLocalizations t, String locale, Birthday b) {
  final month = DateFormat.MMMM(locale).format(DateTime(2000, b.month));
  final day = t.personNoteDayMonth(b.day, month);
  return switch (b.year) {
    final year? => '$day $year',
    null => day,
  };
}

/// [value] after what it is for: "mobile: 0170 123", the value alone
/// without a label.
String personLabelled(String label, String value) => switch (label.trim()) {
  '' => value,
  final label => '$label: $value',
};

/// A postal address on one line: its street's lines, postal code with
/// city, region and country, the empty ones left out, as the desktop
/// shows it.
String personAddressLine(PersonAddress address) {
  final town = [
    address.postalCode,
    address.locality,
  ].where((part) => part.isNotEmpty).join(' ');
  return [
    ...address.street.split('\n'),
    town,
    address.region,
    address.country,
  ].where((part) => part.trim().isNotEmpty).join(', ');
}

/// The company and job title of [person], "Acme · Buyer"; null for
/// neither.
String? personWork(PersonNote person) =>
    switch ([?person.company, ?person.role]) {
      [] => null,
      final parts => parts.join(' · '),
    };

/// What a card says of the Person [person] under its name (obf-1241):
/// its company and job title, its birthday, its first phone number and
/// its first email address.
List<String> personGlance(
  AppLocalizations t,
  String locale,
  PersonNote person,
) => [
  ?personWork(person),
  if (person.birthday case final birthday?)
    personBirthdayText(t, locale, birthday),
  if (person.phones.firstOrNull case final phone?)
    personLabelled(phone.label, phone.number),
  if (person.emails.firstOrNull case final email?)
    personLabelled(email.label, email.address),
];

/// The `tel:` address a phone number is called at: its digits and the
/// signs a dialer knows, spaces and dashes left out.
Uri personPhoneUri(String number) =>
    Uri(scheme: 'tel', path: number.replaceAll(RegExp(r'[^0-9+*#]'), ''));

/// The `mailto:` address an email is written to.
Uri personEmailUri(String address) => Uri(scheme: 'mailto', path: address);

/// A phone number, an email address or a website of a Person where it is
/// read (obf-1241): in the accent, a tap opens it in the app it belongs
/// to, the phone app with the number, the mail app or the browser.
class PersonLink extends StatelessWidget {
  final String words;
  final Uri address;

  /// What a tap does, for the screen reader.
  final String hint;

  const PersonLink({
    super.key,
    required this.words,
    required this.address,
    required this.hint,
  });

  /// Opens [address] by [open]; where no app takes it, nothing happens.
  Future<void> _open(LinkOpen open) async {
    try {
      await open(address);
    } catch (_) {
      // No phone, mail app or browser to take it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      link: true,
      hint: hint,
      child: InkWell(
        onTap: () => unawaited(_open(LinkOpenScope.of(context))),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            words,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}

/// A Person on its detailed card (obf-1241), under its name and text:
/// its company and job title, its birthday, all its phone numbers and
/// email addresses, a tap calling or writing to one, its postal
/// addresses and its website, a tap opening it. Nothing for a Note that
/// is no Person.
class CardPerson extends StatefulWidget {
  final Notes notes;
  final String noteId;

  /// The Note's kind as its list read it; read here when null.
  final NoteKind Function()? kind;

  const CardPerson({
    super.key,
    required this.notes,
    required this.noteId,
    this.kind,
  });

  @override
  State<CardPerson> createState() => _CardPersonState();
}

class _CardPersonState extends State<CardPerson> {
  PersonNote? _person;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CardPerson old) {
    super.didUpdateWidget(old);
    // Its fields change without its text, so this reads every time the
    // card is built anew.
    _load();
  }

  void _load() {
    final kind =
        widget.kind?.call() ?? NoteKinds(widget.notes.store).of(widget.noteId);
    _person = kind == NoteKind.person
        ? PersonNotes(widget.notes.store).byNote(widget.noteId)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final person = _person;
    if (person == null) return const SizedBox.shrink();
    final t = context.t;
    final met = personMetTallies(
      widget.notes.store,
      widget.noteId,
      closed: LockScope.of(context)?.closedAreas ?? const {},
    );
    final locale = Localizations.localeOf(context).toString();
    final style = Theme.of(context).textTheme.bodyMedium;
    Widget line(String words) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(words, style: style),
    );
    return Column(
      key: const ValueKey('card-person'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (personWork(person) case final work?) line(work),
        if (person.birthday case final birthday?)
          line(personBirthdayText(t, locale, birthday)),
        for (final (i, phone) in person.phones.indexed)
          PersonLink(
            key: ValueKey('card-person-phone-$i'),
            words: personLabelled(phone.label, phone.number),
            address: personPhoneUri(phone.number),
            hint: t.personNoteCall,
          ),
        for (final (i, email) in person.emails.indexed)
          PersonLink(
            key: ValueKey('card-person-email-$i'),
            words: personLabelled(email.label, email.address),
            address: personEmailUri(email.address),
            hint: t.personNoteWriteEmail,
          ),
        for (final address in person.addresses)
          line(personLabelled(address.label, personAddressLine(address))),
        if (person.website case final website?)
          switch (loginWebAddress(website)) {
            final web? => PersonLink(
              key: const ValueKey('card-person-website'),
              words: website,
              address: web,
              hint: t.personNoteOpenWebsite,
            ),
            null => line(website),
          },
        // The Tallies it met as their own detailed card shows them: a
        // chart per field, the latest five entries and "Add entry"
        // (obf-1353).
        for (final tally in met) ...[
          Padding(
            key: ValueKey('card-person-met-${tally.id}'),
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              LinkedFrom.nameOf(tally),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          CardTally(
            key: ValueKey('card-person-tally-${tally.id}'),
            notes: widget.notes,
            noteId: tally.id,
          ),
        ],
      ],
    );
  }
}

/// The Tallies the Person [noteId] met (obf-1353): the other Notes of
/// its Relations "Met" that are Tallies, each once, in the order its
/// Relations show, but those of the [closed] locked Areas.
List<Note> personMetTallies(
  Store store,
  String noteId, {
  Set<String> closed = const {},
}) {
  final tallies = Tallies(store);
  final seen = <String>{};
  return [
    for (final shown in Relations(store).of(noteId, closed: closed))
      if (shown.relation.kind == RelationKinds.met &&
          seen.add(shown.other.id) &&
          tallies.isTally(shown.other.id))
        shown.other,
  ];
}

/// Offers the Area "People" after the Person [noteId] was made
/// (obf-1241), when it is the first ([PersonNotes.offersPeopleArea]):
/// "Make People Area" makes it with the Person in it, neither locked nor
/// hidden from AI; "Not now" leaves all as it is. Whether it was made.
Future<bool> offerPeopleArea(
  BuildContext context,
  Store store,
  String noteId,
) async {
  final persons = PersonNotes(store);
  if (!persons.offersPeopleArea(noteId)) return false;
  final t = context.t;
  final take = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('people-area-offer'),
      title: Text(t.peopleAreaOfferTitle),
      content: Text(t.peopleAreaOfferText),
      actions: [
        TextButton(
          key: const ValueKey('people-area-not-now'),
          onPressed: () => Navigator.of(context).pop(false),
          child: ActionWords(Icons.snooze, Text(t.notNow)),
        ),
        FilledButton(
          key: const ValueKey('people-area-make'),
          onPressed: () => Navigator.of(context).pop(true),
          child: ActionWords(Icons.add, Text(t.peopleAreaMake)),
        ),
      ],
    ),
  );
  if (!context.mounted || take != true) return false;
  // A sync while it asked may have made another first.
  if (!persons.offersPeopleArea(noteId)) return false;
  persons.makePeopleArea(t.peopleAreaName, noteId: noteId);
  return true;
}

/// One phone number or email address as typed: what it is for and the
/// number or address.
class _TypedRow {
  final label = TextEditingController();
  final value = TextEditingController();

  /// The value's field, which an added row starts in.
  final focus = FocusNode();

  _TypedRow({String label = '', String value = ''}) {
    this.label.text = label;
    this.value.text = value;
  }

  void dispose() {
    label.dispose();
    value.dispose();
    focus.dispose();
  }
}

/// One postal address as typed.
class _TypedAddress {
  final label = TextEditingController();
  final street = TextEditingController();
  final postalCode = TextEditingController();
  final locality = TextEditingController();
  final region = TextEditingController();
  final country = TextEditingController();

  /// The street's field, which an added address starts in.
  final focus = FocusNode();

  _TypedAddress([PersonAddress address = const PersonAddress()]) {
    label.text = address.label;
    street.text = address.street;
    postalCode.text = address.postalCode;
    locality.text = address.locality;
    region.text = address.region;
    country.text = address.country;
  }

  PersonAddress get typed => PersonAddress(
    label: _oneLine(label.text),
    street: street.text,
    postalCode: _oneLine(postalCode.text),
    locality: _oneLine(locality.text),
    region: _oneLine(region.text),
    country: _oneLine(country.text),
  );

  void dispose() {
    for (final c in [label, street, postalCode, locality, region, country]) {
      c.dispose();
    }
    focus.dispose();
  }
}

/// [typed] on one line: a line break pasted in goes.
String _oneLine(String typed) => typed.replaceAll(RegExp('[\r\n]'), '');

/// The fields of a Person in its Note's editor (obf-1241), under its name
/// and description; nothing while the Note is no Person: its picture,
/// one of the Note's photos a tap picks; its name parts; its birthday as
/// a day, a month and a year that may stay empty; its phone numbers,
/// email and postal addresses, each with what it is for; its company, job
/// title and website. What is typed is written once its field, or its
/// birthday or list, is left, or the editor is ([typed]), never a key at
/// a time. Who may not change the Note reads them, a phone number calling
/// on a tap, an email address writing and the website opening. It follows
/// the log, never over a field being typed in.
class PersonSection extends StatefulWidget {
  final Notes notes;
  final String noteId;

  /// Tells it to write what is typed, as the editor saves its text.
  final TypedLines typed;

  const PersonSection({
    super.key,
    required this.notes,
    required this.noteId,
    required this.typed,
  });

  @override
  State<PersonSection> createState() => _PersonSectionState();
}

class _PersonSectionState extends State<PersonSection> with ReloadsOnLogChange {
  late final _persons = PersonNotes(widget.notes.store);
  PersonNote? _person;
  var _changes = false;
  List<String> _photos = const [];

  final _lines = {
    for (final field in PersonKeys.lines) field: TextEditingController(),
  };
  final _day = TextEditingController();
  final _month = TextEditingController();
  final _year = TextEditingController();

  /// Whether the birthday typed is no day of the calendar: it is not
  /// written and stays as typed until it is one.
  var _noSuchDay = false;

  var _phones = <_TypedRow>[];
  var _emails = <_TypedRow>[];
  var _addresses = <_TypedAddress>[];

  /// Each field of one line, the birthday and each list, by its key in
  /// [PersonKeys]: whether one of its fields is typed in, and the moment
  /// none is any more, which writes it.
  final _groups = {
    for (final group in [
      ...PersonKeys.lines,
      PersonKeys.birthday,
      PersonKeys.phones,
      PersonKeys.emails,
      PersonKeys.addresses,
    ])
      group: FocusNode(canRequestFocus: false, skipTraversal: true),
  };

  /// What each group holds as last read or written: a group is filled
  /// again only when the log holds something else, so what is typed and
  /// not yet written, such as a row added empty, stays.
  final _known = <String, Object?>{};

  @override
  Store get log => widget.notes.store;

  @override
  void reloadLog() => setState(_load);

  @override
  void initState() {
    super.initState();
    widget.typed.listen(_keepAll);
    _load();
  }

  @override
  void didUpdateWidget(PersonSection old) {
    super.didUpdateWidget(old);
    if (old.typed != widget.typed) {
      old.typed.forget(_keepAll);
      widget.typed.listen(_keepAll);
    }
    _load();
  }

  @override
  void dispose() {
    widget.typed.forget(_keepAll);
    for (final c in [..._lines.values, _day, _month, _year]) {
      c.dispose();
    }
    for (final row in [..._phones, ..._emails]) {
      row.dispose();
    }
    for (final address in _addresses) {
      address.dispose();
    }
    for (final node in _groups.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _load() {
    final person = _person = _persons.byNote(widget.noteId);
    _changes = person != null && _persons.mayChange(widget.noteId);
    _photos = widget.notes.byId(widget.noteId)?.photos ?? const [];
    if (person == null) return;
    for (final group in _groups.keys) {
      final stored = _valueOf(person, group);
      if (_known.containsKey(group) && _same(_known[group], stored)) continue;
      _known[group] = stored;
      // What is typed there now is written when it is left.
      if (_groups[group]?.hasFocus ?? false) continue;
      _fill(person, group);
    }
  }

  static Object? _valueOf(PersonNote person, String group) => switch (group) {
    PersonKeys.prefix => person.prefix,
    PersonKeys.givenName => person.givenName,
    PersonKeys.middleName => person.middleName,
    PersonKeys.familyName => person.familyName,
    PersonKeys.suffix => person.suffix,
    PersonKeys.company => person.company,
    PersonKeys.role => person.role,
    PersonKeys.website => person.website,
    PersonKeys.birthday => person.birthday,
    PersonKeys.phones => person.phones,
    PersonKeys.emails => person.emails,
    PersonKeys.addresses => person.addresses,
    _ => null,
  };

  static bool _same(Object? a, Object? b) => switch ((a, b)) {
    (final List<Object?> a, final List<Object?> b) => listEquals(a, b),
    _ => a == b,
  };

  /// Fills the fields of [group] with what [person] holds.
  void _fill(PersonNote person, String group) {
    switch (group) {
      case PersonKeys.birthday:
        final birthday = person.birthday;
        _day.text = birthday?.day.toString() ?? '';
        _month.text = birthday?.month.toString() ?? '';
        _year.text = birthday?.year?.toString() ?? '';
        _noSuchDay = false;
      case PersonKeys.phones:
        _dropLater(_phones);
        _phones = [
          for (final p in person.phones)
            _TypedRow(label: p.label, value: p.number),
        ];
      case PersonKeys.emails:
        _dropLater(_emails);
        _emails = [
          for (final e in person.emails)
            _TypedRow(label: e.label, value: e.address),
        ];
      case PersonKeys.addresses:
        final old = _addresses;
        _addresses = [for (final a in person.addresses) _TypedAddress(a)];
        WidgetsBinding.instance.addPostFrameCallback((_) {
          for (final address in old) {
            address.dispose();
          }
        });
      default:
        _lines[group]?.text = switch (_valueOf(person, group)) {
          final String value => value,
          _ => '',
        };
    }
  }

  /// Disposes [rows] once the fields showing them are gone.
  void _dropLater(List<_TypedRow> rows) {
    if (rows.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in rows) {
        row.dispose();
      }
    });
  }

  void _keepAll({required bool leaving}) {
    for (final group in _groups.keys) {
      // A birthday still being typed is judged once it is left.
      _keep(group, quiet: !leaving && (_groups[group]?.hasFocus ?? false));
    }
  }

  /// Writes what is typed into [group], where this Device may still
  /// change the Person; a sync since the page was read may have taken
  /// that away. A birthday that is no day stays as it was, and says so
  /// unless [quiet].
  void _keep(String group, {bool quiet = false}) {
    if (!mounted || _person == null) return;
    final id = widget.noteId;
    if (!_persons.mayChange(id)) return;
    switch (group) {
      case PersonKeys.birthday:
        final (fits, birthday) = _typedBirthday();
        if (!fits) {
          if (!quiet && !_noSuchDay) setState(() => _noSuchDay = true);
          return;
        }
        if (_noSuchDay) setState(() => _noSuchDay = false);
        _persons.setBirthday(id, birthday);
      case PersonKeys.phones:
        _persons.setPhones(id, [
          for (final row in _phones)
            PersonPhone(
              label: _oneLine(row.label.text),
              number: _oneLine(row.value.text),
            ),
        ]);
      case PersonKeys.emails:
        _persons.setEmails(id, [
          for (final row in _emails)
            PersonEmail(
              label: _oneLine(row.label.text),
              address: _oneLine(row.value.text),
            ),
        ]);
      case PersonKeys.addresses:
        _persons.setAddresses(id, [
          for (final address in _addresses) address.typed,
        ]);
      default:
        final typed = _lines[group]?.text;
        if (typed == null) return;
        _persons.setText(id, group, _oneLine(typed));
    }
    // What it wrote is known: the log's change fills nothing in again.
    if (_persons.byNote(id) case final stored?) {
      _known[group] = _valueOf(stored, group);
    }
  }

  /// The birthday typed: whether it is one, and which; none while all
  /// three fields are empty.
  (bool, Birthday?) _typedBirthday() {
    final day = _day.text.trim();
    final month = _month.text.trim();
    final year = _year.text.trim();
    if (day.isEmpty && month.isEmpty && year.isEmpty) return (true, null);
    final d = int.tryParse(day);
    final m = int.tryParse(month);
    final y = year.isEmpty ? null : int.tryParse(year);
    if (d == null || m == null || (year.isNotEmpty && y == null)) {
      return (false, null);
    }
    final birthday = Birthday(year: y, month: m, day: d);
    return birthday.isValid ? (true, birthday) : (false, null);
  }

  void _pickPicture(String hash) {
    final id = widget.noteId;
    if (!_persons.mayChange(id)) {
      setState(_load);
      return;
    }
    _persons.setPhoto(id, hash);
    setState(_load);
  }

  void _addRow(List<_TypedRow> rows) {
    final row = _TypedRow();
    setState(() => rows.add(row));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) row.focus.requestFocus();
    });
  }

  void _removeRow(List<_TypedRow> rows, int i, String group) {
    final row = rows[i];
    setState(() => rows.removeAt(i));
    _dropLater([row]);
    _keep(group);
  }

  void _addAddress() {
    final address = _TypedAddress();
    setState(() => _addresses.add(address));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) address.focus.requestFocus();
    });
  }

  void _removeAddress(int i) {
    final address = _addresses[i];
    setState(() => _addresses.removeAt(i));
    WidgetsBinding.instance.addPostFrameCallback((_) => address.dispose());
    _keep(PersonKeys.addresses);
  }

  /// The words of the field of one line [field].
  static String _lineName(AppLocalizations t, String field) => switch (field) {
    PersonKeys.prefix => t.personNotePrefix,
    PersonKeys.givenName => t.personNoteGivenName,
    PersonKeys.middleName => t.personNoteMiddleName,
    PersonKeys.familyName => t.personNoteFamilyName,
    PersonKeys.suffix => t.personNoteSuffix,
    PersonKeys.company => t.personNoteCompany,
    PersonKeys.role => t.personNoteRole,
    _ => t.personNoteWebsite,
  };

  /// The key of the field of one line [field]: `person-given-name`.
  static String _lineKey(String field) =>
      'person-${field.substring('person:'.length).replaceAll('_', '-')}';

  @override
  Widget build(BuildContext context) {
    final person = _person;
    if (person == null) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('person-section'),
      padding: const EdgeInsets.only(bottom: 8),
      child: _changes ? _fields(context) : _read(context, person),
    );
  }

  /// What may be changed, as fields.
  Widget _fields(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    final label = theme.textTheme.labelMedium?.copyWith(color: weak);
    final gap = const SizedBox(height: 8);
    Widget heading(String words) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Text(words, style: label),
    );
    // Written once none of its fields is typed in any more.
    Widget group(String group, Widget child) => Focus(
      focusNode: _groups[group],
      onFocusChange: (has) {
        if (!has) _keep(group);
      },
      child: child,
    );
    InputDecoration named(String words, {String? hint}) =>
        InputDecoration(labelText: words, hintText: hint, isDense: true);
    Widget line(String field, {TextInputType? keyboard}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: group(
        field,
        TextField(
          key: ValueKey(_lineKey(field)),
          controller: _lines[field],
          keyboardType: keyboard,
          textCapitalization: keyboard == null
              ? TextCapitalization.words
              : TextCapitalization.none,
          decoration: named(_lineName(t, field)),
        ),
      ),
    );
    Widget number(String key, TextEditingController c, String words) =>
        Expanded(
          child: TextField(
            key: ValueKey(key),
            controller: c,
            keyboardType: TextInputType.number,
            decoration: named(words),
          ),
        );
    Widget add(String key, String words, VoidCallback onPressed) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: ValueKey(key),
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
        onPressed: onPressed,
        icon: besideWords(context, const Icon(Icons.add)),
        label: ActionWords(Icons.add, Text(words)),
      ),
    );
    Widget remove(String key, String words, VoidCallback onPressed) =>
        IconButton(
          key: ValueKey(key),
          tooltip: words,
          onPressed: onPressed,
          icon: ActionIcon(Icon(Icons.close), words),
        );
    Widget rows(
      String kind,
      List<_TypedRow> rows,
      String group,
      String valueName,
      String removeName,
      TextInputType keyboard,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed)
          Padding(
            key: ObjectKey(row),
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: ValueKey('person-$kind-label-$i'),
                    controller: row.label,
                    decoration: named(
                      t.personNoteLabel,
                      hint: t.personNoteLabelHint,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: ValueKey('person-$kind-$i'),
                    controller: row.value,
                    focusNode: row.focus,
                    keyboardType: keyboard,
                    decoration: named(valueName),
                  ),
                ),
                remove(
                  'person-$kind-remove-$i',
                  removeName,
                  () => _removeRow(rows, i, group),
                ),
              ],
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_photos.isNotEmpty) ...[
          heading(t.personNotePicture),
          _Picture(
            photos: _photos,
            picked: _person?.photo,
            onPick: _pickPicture,
          ),
          gap,
        ],
        // Its tip says what it keeps and that Search finds it by it.
        Spotlight(
          id: 'editor-person',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final field in [
                PersonKeys.prefix,
                PersonKeys.givenName,
                PersonKeys.middleName,
                PersonKeys.familyName,
                PersonKeys.suffix,
              ])
                line(field),
            ],
          ),
        ),
        heading(t.personNoteBirthday),
        // Its tip says a birthday reminds every year (obf-1243).
        Spotlight(
          id: 'editor-person-birthday',
          child: group(
            PersonKeys.birthday,
            Row(
              children: [
                number('person-birthday-day', _day, t.personNoteDay),
                const SizedBox(width: 8),
                number('person-birthday-month', _month, t.personNoteMonth),
                const SizedBox(width: 8),
                number('person-birthday-year', _year, t.personNoteYear),
              ],
            ),
          ),
        ),
        if (_noSuchDay)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              t.personNoteNoSuchDay,
              key: const ValueKey('person-no-such-day'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        heading(t.personNotePhones),
        group(
          PersonKeys.phones,
          rows(
            'phone',
            _phones,
            PersonKeys.phones,
            t.personNotePhone,
            t.personNoteRemovePhone,
            TextInputType.phone,
          ),
        ),
        add('person-phone-add', t.personNoteAddPhone, () => _addRow(_phones)),
        heading(t.personNoteEmails),
        group(
          PersonKeys.emails,
          rows(
            'email',
            _emails,
            PersonKeys.emails,
            t.personNoteEmail,
            t.personNoteRemoveEmail,
            TextInputType.emailAddress,
          ),
        ),
        add('person-email-add', t.personNoteAddEmail, () => _addRow(_emails)),
        heading(t.personNoteAddresses),
        group(
          PersonKeys.addresses,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, address) in _addresses.indexed)
                Padding(
                  key: ObjectKey(address),
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextField(
                              key: ValueKey('person-address-label-$i'),
                              controller: address.label,
                              decoration: named(
                                t.personNoteLabel,
                                hint: t.personNoteLabelHint,
                              ),
                            ),
                          ),
                          remove(
                            'person-address-remove-$i',
                            t.personNoteRemoveAddress,
                            () => _removeAddress(i),
                          ),
                        ],
                      ),
                      gap,
                      TextField(
                        key: ValueKey('person-address-street-$i'),
                        controller: address.street,
                        focusNode: address.focus,
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.words,
                        minLines: 1,
                        maxLines: null,
                        decoration: named(t.personNoteStreet),
                      ),
                      gap,
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              key: ValueKey('person-address-postal-code-$i'),
                              controller: address.postalCode,
                              decoration: named(t.personNotePostalCode),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: TextField(
                              key: ValueKey('person-address-city-$i'),
                              controller: address.locality,
                              textCapitalization: TextCapitalization.words,
                              decoration: named(t.personNoteCity),
                            ),
                          ),
                        ],
                      ),
                      gap,
                      TextField(
                        key: ValueKey('person-address-region-$i'),
                        controller: address.region,
                        textCapitalization: TextCapitalization.words,
                        decoration: named(t.personNoteRegion),
                      ),
                      gap,
                      TextField(
                        key: ValueKey('person-address-country-$i'),
                        controller: address.country,
                        textCapitalization: TextCapitalization.words,
                        decoration: named(t.personNoteCountry),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        add('person-address-add', t.personNoteAddAddress, _addAddress),
        gap,
        line(PersonKeys.company),
        line(PersonKeys.role),
        line(PersonKeys.website, keyboard: TextInputType.url),
      ],
    );
  }

  /// What may only be read, as words: the fields that hold something, a
  /// phone number calling on a tap, an email address writing and the
  /// website opening.
  Widget _read(BuildContext context, PersonNote person) {
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    final label = theme.textTheme.labelMedium?.copyWith(color: weak);
    final value = theme.textTheme.bodyLarge;
    final locale = Localizations.localeOf(context).toString();
    Widget field(String key, String name, List<Widget> shown) => Padding(
      key: ValueKey(key),
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: label),
          ...shown,
        ],
      ),
    );
    final website = person.website;
    final web = website == null ? null : loginWebAddress(website);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_photos.isNotEmpty && person.photo != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: NotePhoto(hash: person.photo ?? '', size: 96),
            ),
          ),
        for (final line in PersonKeys.lines)
          if (line != PersonKeys.website)
            if (_valueOf(person, line) case final String words)
              field(_lineKey(line), _lineName(t, line), [
                Text(words, style: value),
              ]),
        if (person.birthday case final birthday?)
          field('person-birthday', t.personNoteBirthday, [
            Text(personBirthdayText(t, locale, birthday), style: value),
          ]),
        if (person.phones.isNotEmpty)
          field('person-phones', t.personNotePhones, [
            for (final (i, phone) in person.phones.indexed)
              PersonLink(
                key: ValueKey('person-call-$i'),
                words: personLabelled(phone.label, phone.number),
                address: personPhoneUri(phone.number),
                hint: t.personNoteCall,
              ),
          ]),
        if (person.emails.isNotEmpty)
          field('person-emails', t.personNoteEmails, [
            for (final (i, email) in person.emails.indexed)
              PersonLink(
                key: ValueKey('person-mail-$i'),
                words: personLabelled(email.label, email.address),
                address: personEmailUri(email.address),
                hint: t.personNoteWriteEmail,
              ),
          ]),
        if (person.addresses.isNotEmpty)
          field('person-addresses', t.personNoteAddresses, [
            for (final address in person.addresses)
              Text(
                [
                  if (address.label.trim().isNotEmpty) address.label,
                  ...address.street.split('\n'),
                  [
                    address.postalCode,
                    address.locality,
                  ].where((part) => part.isNotEmpty).join(' '),
                  address.region,
                  address.country,
                ].where((part) => part.trim().isNotEmpty).join('\n'),
                style: value,
              ),
          ]),
        if (website != null)
          field('person-website', t.personNoteWebsite, [
            if (web != null)
              PersonLink(
                key: const ValueKey('person-website-open'),
                words: website,
                address: web,
                hint: t.personNoteOpenWebsite,
              )
            else
              Text(website, style: value),
          ]),
      ],
    );
  }
}

/// The Note's photos in a Person's editor, a tap making one its picture,
/// the picture marked with a frame and a tick.
class _Picture extends StatelessWidget {
  final List<String> photos;
  final String? picked;
  final void Function(String hash) onPick;

  const _Picture({
    required this.photos,
    required this.picked,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final accent = Theme.of(context).colorScheme.primary;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (i, hash) in photos.indexed)
          Semantics(
            key: ValueKey('person-picture-$i'),
            container: true,
            button: true,
            selected: hash == picked,
            label: t.personNoteUsePicture,
            child: Tooltip(
              message: t.personNoteUsePicture,
              child: Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: hash == picked ? accent : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: NotePhoto(
                      hash: hash,
                      size: 56,
                      onTap: () => onPick(hash),
                    ),
                  ),
                  if (hash == picked)
                    PositionedDirectional(
                      end: 0,
                      top: 0,
                      child: Icon(Icons.check_circle, color: accent, size: 20),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
