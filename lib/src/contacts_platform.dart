import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'file_platform.dart';

/// One contact of the phone's contacts as the picker lists it
/// (obf-1242): the phone's own key for it and its name.
class PhoneContact {
  final String id;
  final String name;

  const PhoneContact(this.id, this.name);
}

/// The platform seam for the phone's contacts (obf-1242, ADR 0077):
/// read once and made Persons, or Persons added to them as new contacts.
/// Nothing stays linked. Each permission is asked when it is used.
///
/// The method channel `io.github.paxel.oldbrainfix/contacts`
/// (android/…/Contacts.kt):
/// - `allowRead`, `allowWrite`: asks for reading or writing the contacts
///   where not allowed yet; answers whether it is allowed now.
/// - `list`: every contact, `[{"id": key, "name": shown name}]`.
/// - `read` `{"ids": [key…]}`: the vCard bytes of those contacts, one
///   after the other, as the phone writes them.
/// - `write` `{"people": [person…], "vcard": bytes}`: adds each as a new
///   contact on the phone alone, in no account; answers how many. A
///   person is [androidContact]'s map; `vcard` holds the same people as
///   one vCard 3.0 file, for a platform that reads vCards itself.
/// Widget tests hand in a fake.
abstract interface class ContactsPlatform {
  /// Whether this phone has contacts to read and write.
  bool get available;

  Future<bool> allowRead();

  Future<List<PhoneContact>> list();

  /// The vCard text of the contacts [ids].
  Future<String> read(List<String> ids);

  Future<bool> allowWrite();

  /// Adds [cards] to the phone's contacts as new contacts; how many were
  /// added.
  Future<int> write(List<PersonCard> cards);
}

/// No contacts: the default where none is handed in, and on the iPhone,
/// whose side is not built yet.
class NoContacts implements ContactsPlatform {
  const NoContacts();

  @override
  bool get available => false;

  @override
  Future<bool> allowRead() async => false;

  @override
  Future<List<PhoneContact>> list() async => const [];

  @override
  Future<String> read(List<String> ids) async => '';

  @override
  Future<bool> allowWrite() async => false;

  @override
  Future<int> write(List<PersonCard> cards) async => 0;
}

/// Android's contacts behind the app's method channel.
class AndroidContacts implements ContactsPlatform {
  static const _channel = MethodChannel('io.github.paxel.oldbrainfix/contacts');

  const AndroidContacts();

  @override
  bool get available => true;

  @override
  Future<bool> allowRead() async =>
      await _ask<bool>('allowRead', const {}) ?? false;

  @override
  Future<List<PhoneContact>> list() async {
    final raw = await _ask<List<Object?>>('list', const {}) ?? const [];
    return [
      for (final item in raw)
        if (item case {'id': final String id, 'name': final String name})
          PhoneContact(id, name),
    ];
  }

  @override
  Future<String> read(List<String> ids) async {
    final bytes = await _ask<Uint8List>('read', {'ids': ids});
    return bytes == null ? '' : VCards.decode(bytes);
  }

  @override
  Future<bool> allowWrite() async =>
      await _ask<bool>('allowWrite', const {}) ?? false;

  @override
  Future<int> write(List<PersonCard> cards) async =>
      await _ask<int>('write', {
        'people': [for (final c in cards) androidContact(c)],
        'vcard': utf8.encode(VCards.write(cards)),
      }) ??
      0;

  static Future<T?> _ask<T>(String method, Map<String, Object?> args) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// The person [card] as Android's contacts hold it, for the channel's
/// `write`: the names, the birthday as stored (`--MM-DD` without its
/// year, as Android's contacts write it), and each number, address and
/// email with Android's type for its label (`ContactsContract`'s
/// `TYPE_…` values) and the label itself where Android has no type for
/// it.
Map<String, Object?> androidContact(PersonCard card) {
  Map<String, Object?> typed(String label, Map<String, int> known) {
    final words = [
      for (final w in label.toLowerCase().split(' '))
        if (w.isNotEmpty) w,
    ];
    if (words.isEmpty) return {'type': known['other'], 'label': null};
    final key = words.join(' ');
    if (known[key] case final type?) return {'type': type, 'label': null};
    return {'type': 0, 'label': label};
  }

  return {
    'name': card.name,
    'prefix': card.prefix,
    'given': card.givenName,
    'middle': card.middleName,
    'family': card.familyName,
    'suffix': card.suffix,
    'birthday': card.birthday?.value,
    'company': card.company,
    'role': card.role,
    'website': card.website,
    'notes': card.notes.isEmpty ? null : card.notes,
    'phones': [
      for (final p in card.phones)
        {'number': p.number, ...typed(p.label, _phoneTypes)},
    ],
    'emails': [
      for (final e in card.emails)
        {'address': e.address, ...typed(e.label, _placeTypes)},
    ],
    'addresses': [
      for (final a in card.addresses)
        {
          'street': a.street,
          'locality': a.locality,
          'region': a.region,
          'postalCode': a.postalCode,
          'country': a.country,
          ...typed(a.label, _placeTypes),
        },
    ],
  };
}

/// Android's `Phone.TYPE_…` by label; 0 is a label of its own.
const _phoneTypes = {
  'home': 1,
  'mobile': 2,
  'cell': 2,
  'work': 3,
  'work fax': 4,
  'fax work': 4,
  'home fax': 5,
  'fax home': 5,
  'fax': 5,
  'pager': 6,
  'other': 7,
};

/// Android's `Email.TYPE_…` and `StructuredPostal.TYPE_…` by label.
const _placeTypes = {'home': 1, 'work': 2, 'other': 3};

/// Whether the shared or picked file [file] is a vCard: by its type, as
/// the contacts app shares one, or by its ending.
bool isVcardFile(DeviceFile file) {
  final type = file.type.toLowerCase();
  return type == 'text/x-vcard' ||
      type == 'text/vcard' ||
      type == 'text/directory' ||
      file.name.toLowerCase().endsWith('.vcf') ||
      file.name.toLowerCase().endsWith('.vcard');
}

/// Hands the app's [ContactsPlatform] down to every screen.
class ContactsScope extends InheritedWidget {
  final ContactsPlatform contacts;

  const ContactsScope({
    super.key,
    required this.contacts,
    required super.child,
  });

  /// The app's [ContactsPlatform]; read once, so it does not listen.
  static ContactsPlatform of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ContactsScope>()?.contacts ??
      const NoContacts();

  @override
  bool updateShouldNotify(ContactsScope oldWidget) =>
      contacts != oldWidget.contacts;
}
