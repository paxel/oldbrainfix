import 'dart:convert';

import 'checklists.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'places.dart';
import 'routines.dart';
import 'schedule.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'store.dart';
import 'tallies.dart';
import 'text_format.dart';

/// Field keys of a Person (obf-1241, ADR 0075): its kind lies in the
/// Note's `kind` as a Login's does, `person:<making id>`, and its fields
/// on the entity of its Note, each going by latest wins on its own. The
/// names follow AXT's `Person`; its display name is the Note's Name and
/// its notes the Note's Description.
abstract final class PersonKeys {
  /// The kind's name in the Note's `kind` ([ChecklistKeys.kind]).
  static const person = 'person';

  /// The value of the Note's `kind` for a Person of the making [making].
  static String kindOf(String making) => '$person:$making';

  /// Titles before the name, such as "Dr."; null for none.
  static const prefix = 'person:prefix';

  /// The given name; null for none.
  static const givenName = 'person:given_name';

  /// Further given names; null for none.
  static const middleName = 'person:middle_name';

  /// The family name; null for none.
  static const familyName = 'person:family_name';

  /// Additions after the name, such as "Jr."; null for none.
  static const suffix = 'person:suffix';

  /// The birthday, `YYYY-MM-DD`, or `--MM-DD` without its year
  /// ([Birthday]); null for none.
  static const birthday = 'person:birthday';

  /// The phone numbers, JSON ([PersonPhone]); null for none.
  static const phones = 'person:phones';

  /// The email addresses, JSON ([PersonEmail]); null for none.
  static const emails = 'person:emails';

  /// The postal addresses, JSON ([PersonAddress]); null for none.
  static const addresses = 'person:addresses';

  /// The company the person works for; null for none.
  static const company = 'person:company';

  /// The person's role or job there; null for none.
  static const role = 'person:role';

  /// The person's web address; null for none.
  static const website = 'person:website';

  /// The hash of the Note's photo that is its picture; null for its
  /// first photo.
  static const photo = 'person:photo';

  /// The fields of one line [PersonNotes.setText] sets.
  static const lines = [
    prefix,
    givenName,
    middleName,
    familyName,
    suffix,
    company,
    role,
    website,
  ];

  /// Every field of a Person.
  static const all = [
    prefix,
    givenName,
    middleName,
    familyName,
    suffix,
    birthday,
    phones,
    emails,
    addresses,
    company,
    role,
    website,
    photo,
  ];
}

/// A birthday as far as it is known (obf-1241): its day and month, and
/// its year when known, as AXT's `Date` of a birthday holds it.
class Birthday {
  /// 1 to 9999, or null when not known.
  final int? year;

  /// 1 (January) to 12.
  final int month;

  /// 1 to the days of the month, of a leap year without a year.
  final int day;

  const Birthday({this.year, required this.month, required this.day});

  /// The birthday [value] holds, `YYYY-MM-DD` or `--MM-DD`, of a day
  /// there is; null for none.
  static Birthday? parse(String? value) {
    if (value == null) return null;
    final match = _form.firstMatch(value);
    if (match == null) return null;
    final year = switch (match.group(1)) {
      final y? => int.parse(y),
      null => null,
    };
    final month = int.parse(match.group(2) ?? '');
    final day = int.parse(match.group(3) ?? '');
    final birthday = Birthday(year: year, month: month, day: day);
    return birthday.isValid ? birthday : null;
  }

  static final _form = RegExp(r'^(?:([0-9]{4})|-)-([0-9]{2})-([0-9]{2})$');

  /// Whether it is a day there is: a year of 1 to 9999, a month of 1 to
  /// 12 and a day of that month, of a leap year without a year.
  bool get isValid {
    if (year case final y? when y < 1 || y > 9999) return false;
    if (month < 1 || month > 12) return false;
    return day >= 1 && day <= _daysIn(month, year);
  }

  /// The value of [PersonKeys.birthday]: `YYYY-MM-DD`, or `--MM-DD`.
  String get value {
    String two(int n) => n.toString().padLeft(2, '0');
    final head = switch (year) {
      final y? => y.toString().padLeft(4, '0'),
      null => '-',
    };
    return '$head-${two(month)}-${two(day)}';
  }

  static int _daysIn(int month, int? year) => switch (month) {
    2 => year == null || _leap(year) ? 29 : 28,
    4 || 6 || 9 || 11 => 30,
    _ => 31,
  };

  static bool _leap(int year) =>
      year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

  @override
  bool operator ==(Object other) =>
      other is Birthday &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);
}

/// A phone number of a Person, as AXT's `PersonPhone`: what it is for
/// and the number as typed.
class PersonPhone {
  final String label;
  final String number;

  const PersonPhone({this.label = '', required this.number});

  Map<String, Object?> toJson() => {'label': label, 'number': number};

  @override
  bool operator ==(Object other) =>
      other is PersonPhone && other.label == label && other.number == number;

  @override
  int get hashCode => Object.hash(label, number);
}

/// An email address of a Person, as AXT's `PersonEmail`.
class PersonEmail {
  final String label;
  final String address;

  const PersonEmail({this.label = '', required this.address});

  Map<String, Object?> toJson() => {'address': address, 'label': label};

  @override
  bool operator ==(Object other) =>
      other is PersonEmail && other.label == label && other.address == address;

  @override
  int get hashCode => Object.hash(label, address);
}

/// A postal address of a Person, as AXT's `PersonAddress`: each part
/// empty when not given, the street of one or more lines.
class PersonAddress {
  final String label;
  final String street;
  final String postalCode;
  final String locality;
  final String region;
  final String country;

  const PersonAddress({
    this.label = '',
    this.street = '',
    this.postalCode = '',
    this.locality = '',
    this.region = '',
    this.country = '',
  });

  /// Whether it holds no part but maybe a label.
  bool get isEmpty =>
      street.isEmpty &&
      postalCode.isEmpty &&
      locality.isEmpty &&
      region.isEmpty &&
      country.isEmpty;

  Map<String, Object?> toJson() => {
    'country': country,
    'label': label,
    'locality': locality,
    'postal_code': postalCode,
    'region': region,
    'street': street,
  };

  @override
  bool operator ==(Object other) =>
      other is PersonAddress &&
      other.label == label &&
      other.street == street &&
      other.postalCode == postalCode &&
      other.locality == locality &&
      other.region == region &&
      other.country == country;

  @override
  int get hashCode =>
      Object.hash(label, street, postalCode, locality, region, country);
}

/// A Person as its Note holds it (obf-1241): its display name and notes
/// are the Note's text ([NoteKinds.name], [NoteKinds.description]).
class PersonNote {
  /// The Note that is the Person.
  final String noteId;
  final String? prefix;
  final String? givenName;
  final String? middleName;
  final String? familyName;
  final String? suffix;

  /// Null for none, and for a value that is no birthday.
  final Birthday? birthday;
  final List<PersonPhone> phones;
  final List<PersonEmail> emails;
  final List<PersonAddress> addresses;
  final String? company;
  final String? role;
  final String? website;

  /// The hash of its picture: the photo [PersonKeys.photo] names while
  /// the Note holds it, else the Note's first photo; null for none.
  final String? photo;

  const PersonNote({
    required this.noteId,
    this.prefix,
    this.givenName,
    this.middleName,
    this.familyName,
    this.suffix,
    this.birthday,
    this.phones = const [],
    this.emails = const [],
    this.addresses = const [],
    this.company,
    this.role,
    this.website,
    this.photo,
  });

  /// The texts Search finds it by beside its Name and Description: its
  /// names, company, email addresses and phone numbers.
  List<String> get searchTexts => [
    ?prefix,
    ?givenName,
    ?middleName,
    ?familyName,
    ?suffix,
    ?company,
    for (final e in emails) e.address,
    for (final p in phones) p.number,
  ];
}

/// What of a Person only a Backup's Notes taken back and a Legacy
/// space's Area taken over bring (obf-1382, obf-1390, ADR 0092): whether
/// it is a Person, and its fields as they lie on its Note, those of a
/// Note that was a Person once and lie there unseen too. It lies in a
/// Pack read here alone: no Pack's file writes or reads it, so a Pack
/// handed to others still carries a Person as a Plain Note of its text,
/// its contact details home. The desktop core's `PersonWhole` is the
/// same.
class PersonWhole {
  /// Whether the Note is a Person; false for one of another kind now that
  /// was a Person once, whose fields lie on it unseen (obf-1390).
  final bool isPerson;

  /// Its fields that hold a value, by their keys in the order of
  /// [PersonKeys.all], each as it is stored.
  final List<(String, String)> fields;

  const PersonWhole(this.fields, {this.isPerson = true});

  /// What of a Person the Note [noteId] of [store] holds, a Person when
  /// [isPerson]: its fields as they lie there. Null for a Note that is no
  /// Person and holds no field of one.
  static PersonWhole? of(Store store, String noteId, {required bool isPerson}) {
    final held = store.currentFields(noteId);
    final fields = [
      for (final key in PersonKeys.all)
        if (held[key] case final value?) (key, value),
    ];
    return isPerson || fields.isNotEmpty
        ? PersonWhole(fields, isPerson: isPerson)
        : null;
  }

  /// Makes the new Note [noteId] a Person of a new making, where it is
  /// one, and writes its fields as they were, in the order of
  /// [PersonKeys.all]; its picture only where the Note holds its photo,
  /// written before. Not spawned, as a Login a Pack brings: the Note is
  /// filed already. A Note that is no Person keeps them unseen, to come
  /// back when it is made one (obf-1390). Its birthday writes no Routine,
  /// as on a Device that hears of it by sync: its birthday Routine comes
  /// as the Note's other Routines do, with the mark that ties it to the
  /// birthday (obf-1390, ADR 0076).
  void writeTo(Store store, String noteId) {
    if (isPerson) {
      store.append(
        noteId,
        ChecklistKeys.kind,
        PersonKeys.kindOf(Store.newId()),
      );
    }
    for (final (key, value) in fields) {
      if (key == PersonKeys.photo &&
          store.current(noteId, NoteKeys.photo(value)) == null) {
        continue;
      }
      store.append(noteId, key, value);
    }
  }
}

/// Making Persons of Plain Notes and back, reading and setting their
/// fields (obf-1241, ADR 0075). A Person's fields are changed as its
/// Note is: by its author, or by a Manager of its Area (ADR 0013).
class PersonNotes {
  final Store store;

  PersonNotes(this.store);

  /// Whether the Note [noteId] is a Person.
  bool isPerson(String noteId) =>
      NoteKinds(store).of(noteId) == NoteKind.person;

  /// The Person the Note [noteId] is, trashed or not; null when it is
  /// none.
  PersonNote? byNote(String noteId) {
    if (!isPerson(noteId)) return null;
    final photos = Notes(store).byId(noteId)?.photos ?? const [];
    return read(noteId, store.currentFields(noteId), photos);
  }

  /// Whether this Device may make the Note [noteId] a Person: a Note in
  /// the lists, of a text known here and not code, neither a Tally, a
  /// Session nor a list, Login or Person already, which it may change.
  bool mayMake(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        note.textEditable &&
        note.textFormat != TextFormats.code &&
        parseListKind(store.current(noteId, ChecklistKeys.kind)) == null &&
        !Tallies(store).isTally(noteId) &&
        !Sessions(store).isSessionNote(noteId) &&
        store.mayChange(noteId);
  }

  /// Makes the Plain Note [noteId] a Person: its text stays, its first
  /// line the display name and the rest its notes. The fields it held as
  /// a Person before come back with it. Takes it out of Unsorted, as a
  /// list does.
  void make(String noteId) {
    final note = Notes(store).byId(noteId);
    if (note == null || !mayMake(noteId)) {
      throw StateError('$noteId may not be made a Person here');
    }
    store.batch(() {
      store.append(
        noteId,
        ChecklistKeys.kind,
        PersonKeys.kindOf(Store.newId()),
      );
      if (!note.spawned) {
        store.append(
          noteId,
          NoteKeys.spawned,
          store.clock().toUtc().toIso8601String(),
        );
      }
    });
  }

  /// Makes a new Person named [name] in [place], or in none
  /// (obf-1244): a Note of the name made a Person at once, as "Met with
  /// …" makes one; returns its id. Throws an [ArgumentError] for a name
  /// without words.
  String add(String name, {String? place}) {
    final who = name.trim();
    if (who.isEmpty) {
      throw ArgumentError.value(name, 'name', 'must not be empty');
    }
    return store.batch(() {
      final id = Notes(store).capture(who, place: place).id;
      make(id);
      return id;
    });
  }

  /// Whether this Device may change the Person [noteId]: its fields, and
  /// back to a Plain Note. A Person in the lists, of a text known here,
  /// which it may change.
  bool mayChange(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        note.textEditable &&
        isPerson(noteId) &&
        store.mayChange(noteId);
  }

  /// Turns the Person [noteId] back into a Plain Note of its text. Its
  /// fields stay on the Note unseen and come back when it is a Person
  /// again.
  void toPlain(String noteId) {
    _requireChangeable(noteId);
    store.append(noteId, ChecklistKeys.kind, null);
  }

  /// Sets the field [field] of one line ([PersonKeys.lines]) of the
  /// Person [noteId], trimmed; empty or null for none. Nothing is written
  /// when it is the same.
  void setText(String noteId, String field, String? value) {
    if (!PersonKeys.lines.contains(field)) {
      throw ArgumentError.value(field, 'field', 'no field of one line');
    }
    _set(noteId, field, oneLine(value));
  }

  /// Sets the birthday of the Person [noteId]; null for none. Its
  /// Routine follows it in the same batch (obf-1243, ADR 0076): a new
  /// birthday moves the Person's birthday Routines not in the trash, or
  /// makes one when there is none; none trashes them. The same birthday
  /// again writes nothing, so a birthday Routine the user deleted stays
  /// deleted until the birthday changes. Only where this Device may
  /// change the Routines of the Note's Area (ADR 0013), and only here,
  /// where the birthday is written: a Device that hears of it by sync
  /// makes none.
  void setBirthday(String noteId, Birthday? birthday) {
    if (birthday != null && !birthday.isValid) {
      throw ArgumentError.value(birthday.value, 'birthday', 'no such day');
    }
    _requireChangeable(noteId);
    final value = birthday?.value;
    if (store.current(noteId, PersonKeys.birthday) == value) return;
    store.batch(() {
      store.append(noteId, PersonKeys.birthday, value);
      _followBirthday(noteId, birthday);
    });
  }

  /// The birthday Routines of the Note [noteId] that are not in the
  /// trash (obf-1243): those of it holding [RoutineKeys.birthday], by id.
  List<Routine> birthdayRoutines(String noteId) {
    final routines = Routines(store);
    final all = store.currentFieldsOfType(RoutineKeys.typeRoutine);
    return [
      for (final id in all.keys.toList()..sort())
        if (all[id] case final fields?
            when fields[RoutineKeys.note] == noteId &&
                fields[RoutineKeys.birthday] != null &&
                fields[RoutineKeys.trashed] == null)
          ?routines.byId(id),
    ];
  }

  /// The schedule of the Routine of [birthday] (obf-1243): every year
  /// from its day in [year], all day unless [times] are given; 29
  /// February on 28 February, so it rings every year, a day early in a
  /// leap year.
  static Schedule birthdaySchedule(
    Birthday birthday,
    int year, {
    List<ClockTime> times = const [],
  }) {
    final leapDay = birthday.month == 2 && birthday.day == 29;
    return Schedule(
      start: Day(year, birthday.month, leapDay ? 28 : birthday.day),
      times: times,
      rule: Recurrence(frequency: Frequency.yearly),
    );
  }

  /// Makes, moves or trashes the birthday Routine of the Person [noteId]
  /// for its new [birthday] ([setBirthday]): moved, a Routine keeps its
  /// times of day.
  void _followBirthday(String noteId, Birthday? birthday) {
    if (!store.mayManage(store.areaOf(noteId))) return;
    final routines = Routines(store);
    final live = birthdayRoutines(noteId);
    if (birthday == null) {
      for (final routine in live) {
        routines.trash(routine.id);
      }
      return;
    }
    final year = store.clock().toUtc().year;
    if (live.isEmpty) {
      routines.spawn(
        noteId,
        birthdaySchedule(birthday, year),
        within: (id) => store.append(id, RoutineKeys.birthday, birthday.value),
      );
      return;
    }
    for (final routine in live) {
      routines.reschedule(
        routine.id,
        birthdaySchedule(birthday, year, times: routine.schedule.times),
      );
      if (store.current(routine.id, RoutineKeys.birthday) != birthday.value) {
        store.append(routine.id, RoutineKeys.birthday, birthday.value);
      }
    }
  }

  /// Sets the phone numbers of the Person [noteId] in their order: each
  /// label and number trimmed, those without a number and those twice
  /// left out.
  void setPhones(String noteId, List<PersonPhone> phones) {
    final kept = <PersonPhone>[];
    for (final p in phones) {
      final phone = PersonPhone(
        label: oneLine(p.label) ?? '',
        number: oneLine(p.number) ?? '',
      );
      if (phone.number.isNotEmpty && !kept.contains(phone)) kept.add(phone);
    }
    _set(noteId, PersonKeys.phones, _json([for (final p in kept) p.toJson()]));
  }

  /// Sets the email addresses of the Person [noteId] in their order: each
  /// label and address trimmed, those without an address and those twice
  /// left out.
  void setEmails(String noteId, List<PersonEmail> emails) {
    final kept = <PersonEmail>[];
    for (final e in emails) {
      final email = PersonEmail(
        label: oneLine(e.label) ?? '',
        address: oneLine(e.address) ?? '',
      );
      if (email.address.isNotEmpty && !kept.contains(email)) kept.add(email);
    }
    _set(noteId, PersonKeys.emails, _json([for (final e in kept) e.toJson()]));
  }

  /// Sets the postal addresses of the Person [noteId] in their order:
  /// each part trimmed, the street's lines each trimmed without empty
  /// ones, those without any part and those twice left out.
  void setAddresses(String noteId, List<PersonAddress> addresses) {
    final kept = <PersonAddress>[];
    for (final a in addresses) {
      final address = PersonAddress(
        label: oneLine(a.label) ?? '',
        street: streetOf(a.street),
        postalCode: oneLine(a.postalCode) ?? '',
        locality: oneLine(a.locality) ?? '',
        region: oneLine(a.region) ?? '',
        country: oneLine(a.country) ?? '',
      );
      if (!address.isEmpty && !kept.contains(address)) kept.add(address);
    }
    _set(
      noteId,
      PersonKeys.addresses,
      _json([for (final a in kept) a.toJson()]),
    );
  }

  /// Makes the photo [hash] of the Note the picture of the Person
  /// [noteId]; null for its first photo. Refused for a photo the Note
  /// does not hold.
  void setPhoto(String noteId, String? hash) {
    if (hash != null &&
        !(Notes(store).byId(noteId)?.photos.contains(hash) ?? false)) {
      throw ArgumentError.value(hash, 'hash', 'no photo of the Note');
    }
    _set(noteId, PersonKeys.photo, hash);
  }

  /// Whether to offer the Area "People" for the Person [noteId] made just
  /// now (obf-1241): it is the only Person in the lists.
  bool offersPeopleArea(String noteId) {
    if (!isPerson(noteId)) return false;
    var persons = 0;
    for (final MapEntry(key: id, value: fields)
        in store.currentFieldsOfType(NoteKeys.typeNote).entries) {
      if (fields[NoteKeys.trashed] != null || fields[NoteKeys.merged] != null) {
        continue;
      }
      if (parseListKind(fields[ChecklistKeys.kind])?.list !=
          PersonKeys.person) {
        continue;
      }
      if (id != noteId || ++persons > 1) return false;
    }
    return persons == 1;
  }

  /// Makes the Area [name] for people (obf-1241), or the first free name
  /// after it ([Places.freeAreaName]), with the icon `meetings`, the
  /// Person [noteId] filed into it when one is given, all at once.
  Area makePeopleArea(String name, {String? noteId}) {
    final places = Places(store);
    final area = store.batch(() {
      final area = places.addArea(places.freeAreaName(name));
      places.setIcon(area.id, peopleIcon);
      if (noteId != null) Notes(store).file(noteId, area.id);
      return area;
    });
    return places.areaById(area.id) ?? area;
  }

  /// The icon of the Area for people.
  static const peopleIcon = 'meetings';

  Note _requireChangeable(String noteId) {
    final note = Notes(store).byId(noteId);
    if (note == null || !mayChange(noteId)) {
      throw StateError('the Person $noteId may not be changed here');
    }
    return note;
  }

  void _set(String noteId, String field, String? value) {
    _requireChangeable(noteId);
    if (store.current(noteId, field) == value) return;
    store.append(noteId, field, value);
  }

  /// The Person [noteId] of the current [fields], whose Note holds the
  /// photos [photos].
  static PersonNote read(
    String noteId,
    Map<String, String?> fields,
    List<String> photos,
  ) {
    final picked = fields[PersonKeys.photo];
    return PersonNote(
      noteId: noteId,
      prefix: fields[PersonKeys.prefix],
      givenName: fields[PersonKeys.givenName],
      middleName: fields[PersonKeys.middleName],
      familyName: fields[PersonKeys.familyName],
      suffix: fields[PersonKeys.suffix],
      birthday: Birthday.parse(fields[PersonKeys.birthday]),
      phones: phonesOf(fields[PersonKeys.phones]),
      emails: emailsOf(fields[PersonKeys.emails]),
      addresses: addressesOf(fields[PersonKeys.addresses]),
      company: fields[PersonKeys.company],
      role: fields[PersonKeys.role],
      website: fields[PersonKeys.website],
      photo: picked != null && photos.contains(picked)
          ? picked
          : photos.firstOrNull,
    );
  }

  /// The texts Search finds the Note of [fields] by while it is a Person
  /// ([PersonNote.searchTexts]); none for any other Note.
  static List<String> searchTextsOf(Map<String, String?> fields) =>
      parseListKind(fields[ChecklistKeys.kind])?.list == PersonKeys.person
      ? read('', fields, const []).searchTexts
      : const [];

  /// The phone numbers a value of [PersonKeys.phones] holds: each object
  /// of its list with a number, its texts as they are, others left out.
  static List<PersonPhone> phonesOf(String? value) => [
    for (final o in _objects(value))
      if (_text(o, 'number') case final number when number.isNotEmpty)
        PersonPhone(label: _text(o, 'label'), number: number),
  ];

  /// The email addresses a value of [PersonKeys.emails] holds, as
  /// [phonesOf] reads phones.
  static List<PersonEmail> emailsOf(String? value) => [
    for (final o in _objects(value))
      if (_text(o, 'address') case final address when address.isNotEmpty)
        PersonEmail(label: _text(o, 'label'), address: address),
  ];

  /// The postal addresses a value of [PersonKeys.addresses] holds: each
  /// object of its list with a part, a part that is no text empty.
  static List<PersonAddress> addressesOf(String? value) => [
    for (final o in _objects(value))
      if (PersonAddress(
            label: _text(o, 'label'),
            street: _text(o, 'street'),
            postalCode: _text(o, 'postal_code'),
            locality: _text(o, 'locality'),
            region: _text(o, 'region'),
            country: _text(o, 'country'),
          )
          case final address when !address.isEmpty)
        address,
  ];

  /// The objects of the JSON list [value]; none for a value that is no
  /// list.
  static List<Map<String, Object?>> _objects(String? value) {
    if (value == null) return const [];
    final Object? json;
    try {
      json = jsonDecode(value);
    } on FormatException {
      return const [];
    }
    if (json is! List<Object?>) return const [];
    return [
      for (final item in json)
        if (item is Map<String, Object?>) item,
    ];
  }

  static String _text(Map<String, Object?> o, String key) => switch (o[key]) {
    final String s => s,
    _ => '',
  };

  /// [items] as a field holds them, JSON; null for none.
  static String? _json(List<Map<String, Object?>> items) =>
      items.isEmpty ? null : jsonEncode(items);

  /// [value] as a field of one line holds it: trimmed, null when empty;
  /// a value of more than one line is refused.
  static String? oneLine(String? value) {
    if (value == null) return null;
    if (value.contains('\n') || value.contains('\r')) {
      throw ArgumentError.value(value, 'value', 'more than one line');
    }
    final kept = _trimmed(value);
    return kept.isEmpty ? null : kept;
  }

  /// [text] without white space at its ends, as Rust's `str::trim` takes
  /// it.
  static String trimmed(String text) => _trimmed(text);

  /// The street [street] as an address holds it: its lines each trimmed,
  /// those empty left out, joined by LF.
  static String streetOf(String street) => [
    for (final line in splitLines(street))
      if (_trimmed(line) case final kept when kept.isNotEmpty) kept,
  ].join('\n');
}

/// Whether [c] is a space of Unicode's White_Space property, as Rust's
/// `char::is_whitespace` takes it.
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

/// [text] without white space at its ends ([_isSpace]), as Rust's
/// `str::trim` takes it.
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
