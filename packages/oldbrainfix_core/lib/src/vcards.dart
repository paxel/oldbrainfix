/// People from and to vCard files and the phone's contacts (obf-1242,
/// ADR 0077): a vCard 2.1, 3.0 or 4.0 file read into [PersonCard]s, and
/// Persons written as one vCard 3.0 file. A card made a Person lands in
/// the Area for people; nothing stays linked to where it came from. The
/// desktop core reads and writes the same, byte for byte (`vcards.rs`,
/// the fixtures `vcards.json` and `person-cards`).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'checklists.dart';
import 'imports.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'person_notes.dart';
import 'places.dart';
import 'shared_areas.dart';
import 'store.dart';

/// One person as a vCard holds them: what a Person keeps of them, its
/// name the Note's Name and its notes the Note's Description.
class PersonCard {
  /// The name shown, of one line, never empty.
  final String name;

  /// The notes on them; empty for none.
  final String notes;
  final String? prefix;
  final String? givenName;
  final String? middleName;
  final String? familyName;
  final String? suffix;
  final Birthday? birthday;
  final List<PersonPhone> phones;
  final List<PersonEmail> emails;
  final List<PersonAddress> addresses;
  final String? company;
  final String? role;
  final String? website;

  /// The picture, a JPEG or PNG; null for none.
  final Uint8List? photo;

  const PersonCard({
    required this.name,
    this.notes = '',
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

  /// It as the fixtures hold it, keys sorted, the photo in Base64.
  Map<String, Object?> toJson() => {
    'addresses': [for (final a in addresses) a.toJson()],
    'birthday': birthday?.value,
    'company': company,
    'emails': [for (final e in emails) e.toJson()],
    'familyName': familyName,
    'givenName': givenName,
    'middleName': middleName,
    'name': name,
    'notes': notes,
    'phones': [for (final p in phones) p.toJson()],
    'photo': switch (photo) {
      final p? => base64.encode(p),
      null => null,
    },
    'prefix': prefix,
    'role': role,
    'suffix': suffix,
    'website': website,
  };
}

/// What a vCard file held: its [cards], and how many cards were
/// [skipped] as they named nobody.
class VCardsRead {
  final List<PersonCard> cards;
  final int skipped;

  const VCardsRead(this.cards, this.skipped);
}

/// Reading and writing vCard files (RFC 2426, RFC 6350, and vCard 2.1 as
/// phones still write it).
abstract final class VCards {
  /// The largest vCard file read, pictures and all.
  static const maxBytes = 32 << 20;

  /// The text of the vCard file [bytes]: UTF-8, else Latin-1, a byte
  /// order mark at its start left out.
  static String decode(Uint8List bytes) {
    String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      text = String.fromCharCodes(bytes);
    }
    return text.startsWith('﻿') ? text.substring(1) : text;
  }

  /// The cards of the vCard text [text], in their order: version 2.1,
  /// 3.0 or 4.0, lines folded or not, Quoted-Printable values, labels of
  /// Apple's `X-ABLabel`. A card naming nobody (no FN, N, ORG, email or
  /// phone) is skipped and counted; values that are not what they say
  /// are left out; a picture is taken only from the card itself, a JPEG
  /// or PNG, never fetched.
  static VCardsRead read(String text) {
    final cards = <PersonCard>[];
    var skipped = 0;
    List<_Property>? open;
    for (final line in _unfold(text)) {
      final property = _Property.parse(line);
      if (property == null) continue;
      if (property.name == 'BEGIN' &&
          _upper(PersonNotes.trimmed(property.raw)) == 'VCARD') {
        open = [];
        continue;
      }
      if (property.name == 'END' &&
          _upper(PersonNotes.trimmed(property.raw)) == 'VCARD') {
        if (open != null) {
          final card = _card(open);
          if (card == null) {
            skipped++;
          } else {
            cards.add(card);
          }
        }
        open = null;
        continue;
      }
      open?.add(property);
    }
    return VCardsRead(cards, skipped);
  }

  /// The vCard 3.0 file of [cards], in their order: CRLF line ends, lines
  /// folded at 75 octets, labels that are no vCard type as Apple's
  /// `X-ABLabel`, a birthday without its year as `--MM-DD`.
  static String write(List<PersonCard> cards) {
    final out = StringBuffer();
    for (final card in cards) {
      final lines = <String>[
        'BEGIN:VCARD',
        'VERSION:3.0',
        'FN:${_escape(card.name)}',
        'N:${[card.familyName, card.givenName, card.middleName, card.prefix, card.suffix].map((p) => _escape(p ?? '')).join(';')}',
        if (card.company case final c?) 'ORG:${_escape(c)}',
        if (card.role case final r?) 'TITLE:${_escape(r)}',
        if (card.birthday case final b?) 'BDAY:${b.value}',
      ];
      var group = 0;
      void labelled(
        String property,
        String label,
        String value,
        Map<String, String> types,
      ) {
        final words = [
          for (final w in label.split(' '))
            if (w.isNotEmpty) _lower(w),
        ];
        if (words.every(types.containsKey)) {
          final named = <String>[];
          for (final w in words) {
            final type = types[w] ?? '';
            if (!named.contains(type)) named.add(type);
          }
          final head = named.isEmpty ? '' : ';TYPE=${named.join(',')}';
          lines.add('$property$head:$value');
          return;
        }
        group++;
        lines
          ..add('item$group.$property:$value')
          ..add('item$group.X-ABLabel:${_escape(label)}');
      }

      for (final p in card.phones) {
        labelled('TEL', p.label, _escape(p.number), _phoneTypes);
      }
      for (final e in card.emails) {
        labelled('EMAIL', e.label, _escape(e.address), _placeTypes);
      }
      for (final a in card.addresses) {
        final parts = [
          '',
          '',
          a.street,
          a.locality,
          a.region,
          a.postalCode,
          a.country,
        ].map(_escape).join(';');
        labelled('ADR', a.label, parts, _placeTypes);
      }
      if (card.website case final w?) lines.add('URL:$w');
      if (card.notes.isNotEmpty) lines.add('NOTE:${_escape(card.notes)}');
      if (card.photo case final p?) {
        if (_pictureType(p) case final type?) {
          lines.add('PHOTO;ENCODING=b;TYPE=$type:${base64.encode(p)}');
        }
      }
      lines.add('END:VCARD');
      for (final line in lines) {
        out.write(_fold(line));
      }
    }
    return out.toString();
  }

  /// The labels of a phone number written as vCard types, and back.
  static const _phoneTypes = {
    'mobile': 'CELL',
    'cell': 'CELL',
    'home': 'HOME',
    'work': 'WORK',
    'fax': 'FAX',
    'pager': 'PAGER',
  };

  /// The labels of an email or postal address written as vCard types.
  static const _placeTypes = {'home': 'HOME', 'work': 'WORK'};

  /// The vCard types read as the label of a phone number.
  static const _phoneLabels = {
    'CELL': 'mobile',
    'HOME': 'home',
    'WORK': 'work',
    'FAX': 'fax',
    'PAGER': 'pager',
  };

  /// The vCard types read as the label of an email or postal address.
  static const _placeLabels = {'HOME': 'home', 'WORK': 'work'};

  /// The logical lines of [text]: a line starting with a space or a tab
  /// goes on the one before without it, as does the line after one of a
  /// Quoted-Printable value ending in `=`, without the `=`. Empty lines
  /// are left out. A logical line is joined once from its pieces, so a
  /// picture folded over thousands of lines costs no more than its length
  /// (obf-1266).
  static List<String> _unfold(String text) {
    final lines = <String>[];
    final parts = <String>[];
    void close() {
      if (parts.isEmpty) return;
      final line = parts.length == 1 ? parts.single : parts.join();
      if (line.isNotEmpty) lines.add(line);
      parts.clear();
    }

    for (final line in text.split(RegExp(r'\r\n|\r|\n'))) {
      if (parts.isNotEmpty && _softBreak(parts.first, parts.last)) {
        final last = parts.removeLast();
        parts
          ..add(last.substring(0, last.length - 1))
          ..add(line);
        continue;
      }
      if (parts.isNotEmpty && (line.startsWith(' ') || line.startsWith('\t'))) {
        parts.add(line.substring(1));
        continue;
      }
      close();
      parts.add(line);
    }
    close();
    return lines;
  }

  /// Whether the line that starts with [head] and so far ends with
  /// [last] is a Quoted-Printable value going on in the next.
  static bool _softBreak(String head, String last) {
    if (!last.endsWith('=')) return false;
    final colon = head.indexOf(':');
    return colon > 0 &&
        _upper(head.substring(0, colon)).contains('QUOTED-PRINTABLE');
  }

  /// The card of [properties]; null when it names nobody.
  static PersonCard? _card(List<_Property> properties) {
    final labels = <String, String>{};
    for (final p in properties) {
      if (p.name == 'X-ABLABEL' && p.group != null) {
        labels.putIfAbsent(p.group ?? '', () => _appleLabel(p.text));
      }
    }
    String? first(String name) {
      for (final p in properties) {
        if (p.name == name) {
          if (_oneLine(_unescape(p.text)) case final value?) return value;
        }
      }
      return null;
    }

    List<String>? nameParts;
    String? company;
    String? notes;
    Birthday? birthday;
    Uint8List? photo;
    final phones = <PersonPhone>[];
    final emails = <PersonEmail>[];
    final addresses = <PersonAddress>[];
    String labelOf(_Property p, Map<String, String> known) {
      if (labels[p.group] case final label?) return label;
      final words = <String>[];
      for (final type in p.types) {
        if (known[type] case final word? when !words.contains(word)) {
          words.add(word);
        }
      }
      return words.join(' ');
    }

    for (final p in properties) {
      switch (p.name) {
        case 'N' when nameParts == null:
          nameParts = _components(p.text);
        case 'ORG' when company == null:
          company = _oneLine(_components(p.text).first);
        case 'NOTE' when notes == null:
          final text = PersonNotes.trimmed(
            _unescape(p.text).replaceAll(RegExp(r'\r\n|\r'), '\n'),
          );
          if (text.isNotEmpty) notes = text;
        case 'BDAY' when birthday == null:
          birthday = _birthday(p);
        case 'PHOTO' when photo == null:
          photo = _photo(p);
        case 'TEL':
          var number = _unescape(p.text);
          if (_lower(number).startsWith('tel:')) number = number.substring(4);
          if (_oneLine(number) case final n?) {
            phones.add(PersonPhone(label: labelOf(p, _phoneLabels), number: n));
          }
        case 'EMAIL':
          if (_oneLine(_unescape(p.text)) case final address?) {
            emails.add(
              PersonEmail(label: labelOf(p, _placeLabels), address: address),
            );
          }
        case 'ADR':
          final parts = _components(p.text);
          String part(int i) =>
              i < parts.length ? _oneLine(parts[i]) ?? '' : '';
          final street = PersonNotes.streetOf(
            [
              for (final i in [2, 1, 0])
                if (i < parts.length) parts[i],
            ].join('\n'),
          );
          final address = PersonAddress(
            label: labelOf(p, _placeLabels),
            street: street,
            locality: part(3),
            region: part(4),
            postalCode: part(5),
            country: part(6),
          );
          if (!address.isEmpty) addresses.add(address);
      }
    }
    String? namePart(int i) {
      final parts = nameParts;
      if (parts == null || i >= parts.length) return null;
      return _oneLine(parts[i]);
    }

    final family = namePart(0);
    final given = namePart(1);
    final middle = namePart(2);
    final prefix = namePart(3);
    final suffix = namePart(4);
    final fromParts = [?prefix, ?given, ?middle, ?family, ?suffix].join(' ');
    final name =
        first('FN') ??
        (fromParts.isEmpty ? null : fromParts) ??
        company ??
        emails.firstOrNull?.address ??
        phones.firstOrNull?.number;
    if (name == null) return null;
    return PersonCard(
      name: name,
      notes: notes ?? '',
      prefix: prefix,
      givenName: given,
      middleName: middle,
      familyName: family,
      suffix: suffix,
      birthday: birthday,
      phones: phones,
      emails: emails,
      addresses: addresses,
      company: company,
      role: first('TITLE') ?? first('ROLE'),
      website: first('URL'),
      photo: photo,
    );
  }

  /// The birthday of the BDAY [p]: `YYYY-MM-DD` or `YYYYMMDD`, or
  /// `--MM-DD` or `--MMDD` without the year, a time after it left out;
  /// the year Apple's `X-APPLE-OMIT-YEAR` names is none. Null for a
  /// value that is no day.
  static Birthday? _birthday(_Property p) {
    var value = PersonNotes.trimmed(p.text);
    if (value.codeUnits.any((c) => c > 0x7F)) return null;
    final t = value.indexOf('T');
    if (t > 0) value = value.substring(0, t);
    String? digits;
    var yearless = false;
    if (value.startsWith('--')) {
      var rest = value.substring(2);
      if (rest.length == 5 && rest[2] == '-') {
        rest = rest.substring(0, 2) + rest.substring(3);
      }
      if (rest.length == 4) digits = '0000$rest';
      yearless = true;
    } else if (value.length == 10 && value[4] == '-' && value[7] == '-') {
      digits =
          value.substring(0, 4) + value.substring(5, 7) + value.substring(8);
    } else if (value.length == 8) {
      digits = value;
    }
    if (digits == null || !RegExp(r'^[0-9]{8}$').hasMatch(digits)) {
      return null;
    }
    final omit = p.param('X-APPLE-OMIT-YEAR');
    final year = digits.substring(0, 4);
    final birthday = Birthday(
      year: yearless || omit == year ? null : int.parse(year),
      month: int.parse(digits.substring(4, 6)),
      day: int.parse(digits.substring(6)),
    );
    return birthday.isValid ? birthday : null;
  }

  /// The picture of the PHOTO [p]: Base64 in the card, by its ENCODING
  /// or as a `data:` address; a JPEG or PNG up to
  /// [maxBytes]; null for anything else.
  static Uint8List? _photo(_Property p) {
    String? coded;
    final encoding = _upper(p.param('ENCODING') ?? '');
    if (encoding == 'B' || encoding == 'BASE64') {
      coded = p.raw;
    } else if (_lower(p.raw).startsWith('data:')) {
      final comma = p.raw.indexOf(',');
      if (comma > 0 && _lower(p.raw.substring(0, comma)).endsWith(';base64')) {
        coded = p.raw.substring(comma + 1);
      }
    }
    if (coded == null) return null;
    var clean = coded.replaceAll(RegExp('[ \t\r\n]'), '');
    if (clean.length % 4 == 1) return null;
    while (clean.length % 4 != 0) {
      clean += '=';
    }
    if (!RegExp(r'^[A-Za-z0-9+/]*={0,2}$').hasMatch(clean)) return null;
    final Uint8List bytes;
    try {
      bytes = base64.decode(clean);
    } on FormatException {
      return null;
    }
    if (bytes.length > maxBytes || _pictureType(bytes) == null) return null;
    return bytes;
  }

  /// `JPEG` or `PNG` by the first bytes of [bytes]; null for neither.
  static String? _pictureType(Uint8List bytes) {
    bool starts(List<int> magic) =>
        bytes.length >= magic.length &&
        [for (var i = 0; i < magic.length; i++) bytes[i]].join(',') ==
            magic.join(',');
    if (starts(const [0xFF, 0xD8, 0xFF])) return 'JPEG';
    if (starts(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return 'PNG';
    }
    return null;
  }

  /// Apple's label [text] (`_$!<Mobile>!$_` for its own, else as typed),
  /// unescaped and of one line; empty for none.
  static String _appleLabel(String text) {
    var label = _unescape(text);
    if (label.startsWith(r'_$!<') && label.endsWith(r'>!$_')) {
      label = label.substring(4, label.length - 4);
    }
    return _oneLine(label) ?? '';
  }

  /// The parts of a structured value [text], split at each `;` not
  /// escaped, each unescaped; at least one.
  static List<String> _components(String text) {
    final parts = <String>[];
    final part = StringBuffer();
    var escaped = false;
    for (final rune in text.runes) {
      if (escaped) {
        part
          ..writeCharCode(0x5C)
          ..writeCharCode(rune);
        escaped = false;
      } else if (rune == 0x5C) {
        escaped = true;
      } else if (rune == 0x3B) {
        parts.add(_unescape(part.toString()));
        part.clear();
      } else {
        part.writeCharCode(rune);
      }
    }
    if (escaped) part.writeCharCode(0x5C);
    parts.add(_unescape(part.toString()));
    return parts;
  }

  /// [text] with its escapes read: `\n` and `\N` a line break, any other
  /// escaped character itself.
  static String _unescape(String text) {
    final out = StringBuffer();
    var escaped = false;
    for (final rune in text.runes) {
      if (escaped) {
        out.writeCharCode(rune == 0x6E || rune == 0x4E ? 0x0A : rune);
        escaped = false;
      } else if (rune == 0x5C) {
        escaped = true;
      } else {
        out.writeCharCode(rune);
      }
    }
    if (escaped) out.writeCharCode(0x5C);
    return out.toString();
  }

  /// [text] as a field of one line: its line breaks spaces, trimmed;
  /// null when empty.
  static String? _oneLine(String text) =>
      PersonNotes.oneLine(text.replaceAll(RegExp(r'\r\n|\r|\n'), ' '));

  /// TEXT escaping (RFC 2426, 4): backslash, semicolon and comma, and each
  /// `\r\n`, `\r` or `\n` as one `\n`.
  static String _escape(String text) => text
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll(RegExp(r'\r\n|\r|\n'), '\\n');

  /// [line] with its CRLF, folded so no physical line is longer than 75
  /// octets; a continuation starts with a space, and no UTF-8 sequence is
  /// cut.
  static String _fold(String line) {
    const max = 75;
    final out = StringBuffer();
    var octets = 0;
    for (final rune in line.runes) {
      final size = rune < 0x80
          ? 1
          : rune < 0x800
          ? 2
          : rune < 0x10000
          ? 3
          : 4;
      if (octets + size > max) {
        out.write('\r\n ');
        octets = 1;
      }
      out.writeCharCode(rune);
      octets += size;
    }
    out.write('\r\n');
    return out.toString();
  }

  static String _upper(String text) => String.fromCharCodes([
    for (final c in text.codeUnits) c >= 0x61 && c <= 0x7A ? c - 0x20 : c,
  ]);

  static String _lower(String text) => String.fromCharCodes([
    for (final c in text.codeUnits) c >= 0x41 && c <= 0x5A ? c + 0x20 : c,
  ]);
}

/// One logical line of a vCard: its group, its name in upper case, its
/// parameters, the value as written ([raw]) and as text ([text]),
/// Quoted-Printable read.
class _Property {
  final String? group;
  final String name;

  /// Each parameter's name in upper case and its values; a bare value,
  /// as vCard 2.1 writes them, is an ENCODING or a TYPE.
  final Map<String, List<String>> params;
  final String raw;
  final String text;

  const _Property(this.group, this.name, this.params, this.raw, this.text);

  /// The first value of the parameter [name]; null for none.
  String? param(String name) => params[name]?.firstOrNull;

  /// The TYPE values, in upper case.
  List<String> get types => [
    for (final t in params['TYPE'] ?? const <String>[]) VCards._upper(t),
  ];

  /// The property of [line]; null for a line without a `:`.
  static _Property? parse(String line) {
    final colon = _outsideQuotes(line, 0x3A);
    if (colon.isEmpty) return null;
    final head = line.substring(0, colon.first);
    final raw = line.substring(colon.first + 1);
    final cuts = _outsideQuotes(head, 0x3B);
    final parts = <String>[];
    var from = 0;
    for (final cut in cuts) {
      parts.add(head.substring(from, cut));
      from = cut + 1;
    }
    parts.add(head.substring(from));
    var name = parts.first;
    String? group;
    final dot = name.indexOf('.');
    if (dot >= 0) {
      group = VCards._lower(name.substring(0, dot));
      name = name.substring(dot + 1);
    }
    final params = <String, List<String>>{};
    for (final p in parts.skip(1)) {
      final eq = p.indexOf('=');
      if (eq < 0) {
        final bare = VCards._upper(PersonNotes.trimmed(p));
        final key = _encodings.contains(bare) ? 'ENCODING' : 'TYPE';
        (params[key] ??= []).add(bare);
        continue;
      }
      final key = VCards._upper(PersonNotes.trimmed(p.substring(0, eq)));
      for (final v in p.substring(eq + 1).split(',')) {
        (params[key] ??= []).add(PersonNotes.trimmed(v.replaceAll('"', '')));
      }
    }
    final qp =
        VCards._upper(params['ENCODING']?.firstOrNull ?? '') ==
        'QUOTED-PRINTABLE';
    final text = qp
        ? _charset(_quotedPrintable(raw), params['CHARSET']?.firstOrNull)
        : raw;
    return _Property(group, VCards._upper(name), params, raw, text);
  }

  static const _encodings = {'QUOTED-PRINTABLE', 'BASE64', 'B', '8BIT', '7BIT'};

  /// Where [char] stands in [text] outside double quotes.
  static List<int> _outsideQuotes(String text, int char) {
    final at = <int>[];
    var quoted = false;
    for (var i = 0; i < text.length; i++) {
      final c = text.codeUnitAt(i);
      if (c == 0x22) {
        quoted = !quoted;
      } else if (c == char && !quoted) {
        at.add(i);
      }
    }
    return at;
  }

  /// The bytes of the Quoted-Printable [text]: `=` and two hex digits a
  /// byte, anything else as written in UTF-8.
  static Uint8List _quotedPrintable(String text) {
    final out = BytesBuilder();
    final runes = text.runes.toList();
    for (var i = 0; i < runes.length; i++) {
      final r = runes[i];
      if (r == 0x3D && i + 2 < runes.length) {
        final hi = _hex(runes[i + 1]);
        final lo = _hex(runes[i + 2]);
        if (hi != null && lo != null) {
          out.addByte(hi * 16 + lo);
          i += 2;
          continue;
        }
      }
      out.add(utf8.encode(String.fromCharCode(r)));
    }
    return out.takeBytes();
  }

  static int? _hex(int c) => switch (c) {
    >= 0x30 && <= 0x39 => c - 0x30,
    >= 0x41 && <= 0x46 => c - 0x41 + 10,
    >= 0x61 && <= 0x66 => c - 0x61 + 10,
    _ => null,
  };

  /// [bytes] read in [charset]: UTF-8 when none or UTF-8 is named, its
  /// faults as U+FFFD, else Latin-1.
  static String _charset(Uint8List bytes, String? charset) {
    final named = VCards._upper(charset ?? 'UTF-8');
    if (named == 'UTF-8' || named == 'UTF8') {
      return utf8.decode(bytes, allowMalformed: true);
    }
    return String.fromCharCodes(bytes);
  }
}

/// What [PersonCards.add] made: the Area for people they landed in, the
/// Persons made, in the order of the cards, and those already there that
/// a card matched and gave new values to (obf-1270).
class CardsAdded {
  final String? areaId;
  final List<String> persons;

  /// The Persons already there, or made earlier in the same cards, that
  /// a card matched and gave new values; each once, in the order first
  /// given.
  final List<String> updated;

  /// How many Persons it was to make, when it was stopped before all of
  /// them were in: the [persons] made stay. Null when it was not stopped.
  final int? stopped;

  const CardsAdded(
    this.areaId,
    this.persons, {
    this.updated = const [],
    this.stopped,
  });
}

/// A Person as a card is matched against it (obf-1270): its Name, phone
/// numbers and email addresses, each normalised.
class _Known {
  final String id;
  final String name;
  final Set<String> phones;
  final Set<String> emails;

  _Known(this.id, this.name, this.phones, this.emails);

  /// Whether [name], [phones] and [emails] are this Person's: the same
  /// Name and a phone number or email address in common, or neither
  /// holding any phone number or email address.
  bool matches(String name, Set<String> phones, Set<String> emails) {
    if (name.isEmpty || name != this.name) return false;
    if (phones.isEmpty &&
        emails.isEmpty &&
        this.phones.isEmpty &&
        this.emails.isEmpty) {
      return true;
    }
    if (emails.any(this.emails.contains)) return true;
    for (final p in phones) {
      for (final q in this.phones) {
        if (PersonCards.samePhone(p, q)) return true;
      }
    }
    return false;
  }
}

/// Persons made from cards and cards of Persons (obf-1242, ADR 0077).
class PersonCards {
  final Store store;

  PersonCards(this.store);

  /// The names the Area for people is made with, in every language of
  /// the app (obf-1269): it is found by them, never by its icon.
  static const peopleAreaNames = ['People', 'Personen'];

  /// The Area for people (obf-1269): of the Areas named as it is made
  /// ([peopleAreaNames], case ignored) that are no Shared Area, the
  /// first by name, then id; null when there is none. Never an Area
  /// picked by its icon, which the user may give any Area. A Shared Area
  /// is never taken, so an address book is never handed to its Members.
  Area? peopleArea() {
    final names = {for (final n in peopleAreaNames) n.toLowerCase()};
    final areas = [
      for (final a in Places(store).areas())
        if (names.contains(a.name.trim().toLowerCase()) &&
            !store.isShared(a.id))
          a,
    ];
    areas.sort((a, b) {
      final byName = a.name.compareTo(b.name);
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
    return areas.firstOrNull;
  }

  /// [name] as a match compares it: trimmed, runs of white space as one
  /// space, lower case.
  static String matchedName(String name) =>
      name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// [number] as a match compares it: its digits alone, a leading `00`
  /// or `0` left out.
  static String matchedPhone(String number) {
    var digits = number.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) {
      digits = digits.substring(2);
    } else if (digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return digits;
  }

  /// Whether the matched phone numbers [a] and [b] are one: equal, or one
  /// ending in the other of at least 7 digits, as a number with its
  /// country code ends in the one without.
  static bool samePhone(String a, String b) {
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    final (short, long) = a.length < b.length ? (a, b) : (b, a);
    return short.length >= 7 && long.endsWith(short);
  }

  /// [address] as a match compares it: trimmed, lower case.
  static String matchedEmail(String address) => address.trim().toLowerCase();

  /// Whether the Person [a], its Note named [aName], and the Person [b],
  /// named [bName], are one by the rule a card is matched with a Person
  /// by (obf-1270): the same Name and a phone number or email address in
  /// common, or neither holding any. Grooming offers such Persons for
  /// Join (obf-1282). As `same_person` in `vcards.rs`.
  static bool samePerson(
    String aName,
    PersonNote a,
    String bName,
    PersonNote b,
  ) {
    final other = _known('', bName, b.phones, b.emails);
    return _known(
      '',
      aName,
      a.phones,
      a.emails,
    ).matches(other.name, other.phones, other.emails);
  }

  static _Known _known(
    String id,
    String name,
    Iterable<PersonPhone> phones,
    Iterable<PersonEmail> emails,
  ) => _Known(
    id,
    matchedName(name),
    {
      for (final p in phones)
        if (matchedPhone(p.number) case final n when n.isNotEmpty) n,
    },
    {
      for (final e in emails)
        if (matchedEmail(e.address) case final a when a.isNotEmpty) a,
    },
  );

  /// Makes a Person of each of [cards], in their order, filed into the
  /// Area for people ([peopleArea]); when there is none, it is made as
  /// [PersonNotes.makePeopleArea] makes it, named [areaName]. Each is a
  /// Note of the card's name and notes, its picture the Note's photo,
  /// made a Person with the card's fields; its birthday set as the
  /// Person page sets it, so it gets its yearly Routine (ADR 0076). A
  /// card that matches a Person already there or made from an earlier
  /// card (obf-1270: the same Name and a phone number or email address
  /// in common, or neither with any) makes none: its phone numbers,
  /// email addresses and postal addresses that Person lacks are added,
  /// and so are the fields that Person has empty. Each card in a batch
  /// of its own, as an Import writes each Note; nothing for no cards.
  /// [progress] hears how far it is; [stop] is asked before each card,
  /// as [Imports.notes] asks it, and when it stops before the first, no
  /// Area is made either.
  CardsAdded add(
    List<PersonCard> cards,
    String areaName, {
    ImportProgress? progress,
    Stopping? stop,
  }) {
    if (cards.isEmpty) return const CardsAdded(null, []);
    if (stop?.call() ?? false) {
      return CardsAdded(null, const [], stopped: cards.length);
    }
    final persons = PersonNotes(store);
    final notes = Notes(store);
    final known = <_Known>[
      for (final id in this.persons())
        if (persons.byNote(id) case final p?)
          if (notes.byId(id) case final note?)
            _known(id, NoteKinds.name(note.text), p.phones, p.emails),
    ];
    final made = <String>[];
    final updated = <String>[];
    String? areaId;
    progress?.call(0, cards.length);
    var done = 0;
    for (final card in cards) {
      if (stop?.call() ?? false) {
        return CardsAdded(
          areaId,
          made,
          updated: updated,
          stopped: cards.length,
        );
      }
      final name = matchedName(card.name);
      final phones = {
        for (final p in card.phones)
          if (matchedPhone(p.number) case final n when n.isNotEmpty) n,
      };
      final emails = {
        for (final e in card.emails)
          if (matchedEmail(e.address) case final a when a.isNotEmpty) a,
      };
      final match = known
          .where((k) => k.matches(name, phones, emails))
          .firstOrNull;
      if (match != null) {
        if (_addTo(match.id, card)) {
          if (!updated.contains(match.id) && !made.contains(match.id)) {
            updated.add(match.id);
          }
          match.phones.addAll(phones);
          match.emails.addAll(emails);
        }
      } else {
        areaId ??= (peopleArea() ?? persons.makePeopleArea(areaName)).id;
        final place = areaId;
        final id = store.batch(() {
          final id = notes
              .capture(
                NoteKinds.join(card.name, card.notes),
                place: place,
                photos: [?card.photo],
              )
              .id;
          persons.make(id);
          for (final (field, value) in [
            (PersonKeys.prefix, card.prefix),
            (PersonKeys.givenName, card.givenName),
            (PersonKeys.middleName, card.middleName),
            (PersonKeys.familyName, card.familyName),
            (PersonKeys.suffix, card.suffix),
            (PersonKeys.company, card.company),
            (PersonKeys.role, card.role),
            (PersonKeys.website, card.website),
          ]) {
            persons.setText(id, field, value);
          }
          persons
            ..setPhones(id, card.phones)
            ..setEmails(id, card.emails)
            ..setAddresses(id, card.addresses);
          if (card.birthday case final b?) persons.setBirthday(id, b);
          return id;
        });
        made.add(id);
        known.add(_known(id, card.name, card.phones, card.emails));
      }
      progress?.call(++done, cards.length);
    }
    return CardsAdded(areaId ?? peopleArea()?.id, made, updated: updated);
  }

  /// Gives the Person [id] what [card] holds and it lacks: phone
  /// numbers, email addresses and postal addresses it has none like, and
  /// the fields it has empty (obf-1270). A number of the same digits
  /// takes the card's form (obf-1320), an address of the same postal code
  /// and place the card's (obf-1321), each its label kept, and its picture
  /// when it has none (obf-1319). Whether anything changed.
  bool _addTo(String id, PersonCard card) {
    final persons = PersonNotes(store);
    final person = persons.byNote(id);
    if (person == null) return false;
    final phones = [...person.phones];
    for (final p in card.phones) {
      final n = matchedPhone(p.number);
      if (n.isEmpty) continue;
      final same = phones.indexWhere((q) => matchedPhone(q.number) == n);
      if (same >= 0) {
        phones[same] = PersonPhone(label: phones[same].label, number: p.number);
        continue;
      }
      if (phones.any((q) => samePhone(n, matchedPhone(q.number)))) continue;
      phones.add(p);
    }
    final newPhones = !_sameList(phones, person.phones);
    final emails = [...person.emails];
    for (final e in card.emails) {
      final a = matchedEmail(e.address);
      if (a.isEmpty) continue;
      if (emails.any((f) => matchedEmail(f.address) == a)) continue;
      emails.add(e);
    }
    final addresses = [...person.addresses];
    for (final a in card.addresses) {
      if (a.isEmpty) continue;
      if (addresses.any((b) => _sameAddress(a, b))) continue;
      final place = addresses.indexWhere((b) => _samePlace(a, b));
      if (place >= 0) {
        addresses[place] = PersonAddress(
          label: addresses[place].label,
          street: a.street,
          postalCode: a.postalCode,
          locality: a.locality,
          region: a.region,
          country: a.country,
        );
        continue;
      }
      addresses.add(a);
    }
    final newAddresses = !_sameList(addresses, person.addresses);
    final texts = [
      for (final (field, had, value) in [
        (PersonKeys.prefix, person.prefix, card.prefix),
        (PersonKeys.givenName, person.givenName, card.givenName),
        (PersonKeys.middleName, person.middleName, card.middleName),
        (PersonKeys.familyName, person.familyName, card.familyName),
        (PersonKeys.suffix, person.suffix, card.suffix),
        (PersonKeys.company, person.company, card.company),
        (PersonKeys.role, person.role, card.role),
        (PersonKeys.website, person.website, card.website),
      ])
        if ((had ?? '').isEmpty && (value ?? '').isNotEmpty) (field, value),
    ];
    final birthday = person.birthday == null ? card.birthday : null;
    // The card's picture, only while the Person has none (obf-1319).
    final picture = person.photo == null ? card.photo : null;
    final more =
        picture != null ||
        newPhones ||
        emails.length > person.emails.length ||
        newAddresses ||
        texts.isNotEmpty ||
        birthday != null;
    if (!more) return false;
    store.batch(() {
      if (picture != null) Notes(store).addPhoto(id, picture);
      if (newPhones) persons.setPhones(id, phones);
      if (emails.length > person.emails.length) persons.setEmails(id, emails);
      if (newAddresses) {
        persons.setAddresses(id, addresses);
      }
      for (final (field, value) in texts) {
        persons.setText(id, field, value);
      }
      if (birthday != null) persons.setBirthday(id, birthday);
    });
    return true;
  }

  /// Whether the postal addresses [a] and [b] are one, their labels
  /// aside, case and outer spaces ignored.
  /// Whether the postal addresses [a] and [b] are in one place: the same
  /// postal code and place, case and outer spaces ignored, not both
  /// empty (obf-1321).
  static bool _samePlace(PersonAddress a, PersonAddress b) {
    String m(String s) => s.trim().toLowerCase();
    final code = m(a.postalCode);
    final place = m(a.locality);
    if (code.isEmpty && place.isEmpty) return false;
    return code == m(b.postalCode) && place == m(b.locality);
  }

  /// Whether [a] and [b] hold equal items in the same order.
  static bool _sameList<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameAddress(PersonAddress a, PersonAddress b) {
    String m(String s) => s.trim().toLowerCase();
    return m(a.street) == m(b.street) &&
        m(a.postalCode) == m(b.postalCode) &&
        m(a.locality) == m(b.locality) &&
        m(a.region) == m(b.region) &&
        m(a.country) == m(b.country);
  }

  /// The card of the Person [noteId]: its Name, Description and fields,
  /// its picture when this Device holds its bytes; null when it is no
  /// Person.
  PersonCard? cardOf(String noteId) {
    final person = PersonNotes(store).byNote(noteId);
    final note = Notes(store).byId(noteId);
    if (person == null || note == null) return null;
    return PersonCard(
      name: NoteKinds.name(note.text),
      notes: NoteKinds.description(note.text),
      prefix: person.prefix,
      givenName: person.givenName,
      middleName: person.middleName,
      familyName: person.familyName,
      suffix: person.suffix,
      birthday: person.birthday,
      phones: person.phones,
      emails: person.emails,
      addresses: person.addresses,
      company: person.company,
      role: person.role,
      website: person.website,
      photo: switch (person.photo) {
        final hash? => store.photo(hash),
        null => null,
      },
    );
  }

  /// The Persons in the lists, by Name, then id.
  List<String> persons() {
    final notes = Notes(store);
    final found = <(String, String)>[];
    for (final MapEntry(key: id, value: fields)
        in store.currentFieldsOfType(NoteKeys.typeNote).entries) {
      if (fields[NoteKeys.trashed] != null || fields[NoteKeys.merged] != null) {
        continue;
      }
      if (parseListKind(fields[ChecklistKeys.kind])?.list !=
          PersonKeys.person) {
        continue;
      }
      if (notes.byId(id) case final note?) {
        found.add((NoteKinds.name(note.text), id));
      }
    }
    found.sort((a, b) {
      final byName = a.$1.compareTo(b.$1);
      return byName != 0 ? byName : a.$2.compareTo(b.$2);
    });
    return [for (final (_, id) in found) id];
  }
}
