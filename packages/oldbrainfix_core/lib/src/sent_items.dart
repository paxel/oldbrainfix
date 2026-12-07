import 'dart:convert';
import 'dart:typed_data';

import 'area_keys.dart';
import 'box_keys.dart';
import 'checklists.dart';
import 'entry.dart';
import 'hidden_from_ai.dart';
import 'logins.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'pairing.dart';
import 'pending.dart';
import 'profiles.dart';
import 'routines.dart';
import 'schedule.dart';
import 'shared_areas.dart';
import 'shopping_lists.dart';
import 'signing.dart';
import 'store.dart';
import 'sync.dart';
import 'tallies.dart';
import 'text_boxes.dart';
import 'text_format.dart';

/// Sent Items (CONTEXT.md, ADR 0009, 0015): one Note with its Routines
/// and Reminders, sent as a file through any messenger to another Old
/// Brain Fix user. The file is signed by the sender's Device key and
/// carries a stable id, so a later file with the same id can be told
/// apart as an update; it is encrypted to the recipient's Devices when
/// their keys are known here, else signed only. It carries the sender's
/// signed Profile (ADR 0017, #51). The receiver previews it and accepts
/// it into Unsorted, keeping the Profile, or declines and nothing is
/// kept.
///
/// What travels is the Note's text, the texts of its Sections, the
/// schedules of its Routines and Reminders with their Rings, a sound of
/// one's own with its bytes (obf-1259), and the Lines of its Checklist
/// or Shopping List; a Login's username and addresses, and its password
/// and one-time code when the person said they go along (obf-1200);
/// never its Capture Context, photos or voice recordings.
const sentItemExtension = 'oldbrain';

/// The type a Sent Item is shared as.
const sentItemMimeType = 'application/vnd.oldbrainfix.item';

/// The format a file says it is in: `format`, 1 when missing, and 1 is
/// never written (ADR 0019).
const sentItemFormat = 1;

/// The format of a file whose Note is a Checklist or a Shopping List: a
/// version that does not know Lines refuses it rather than keep its text
/// alone (ADR 0030).
const sentItemListFormat = 2;

/// What the note of a Shopping List's file says under `list`; a
/// Checklist's says nothing there.
const _shoppingList = ShoppingKeys.shopping;

/// The wall clock a Shopping List is read on to be sent: UTC, the same
/// on every Device and in both cores. It decides only the order of its
/// Lines, which all arrive open (ADR 0030).
DateTime _sentWall(DateTime utc) => utc;

/// Whether [json] is in a format this version reads.
bool _inFormat(Object? json) => json is Map && !_laterFormat(json);

/// Whether [json] says a format this version does not read: a file of a
/// later version (ADR 0034). Only an absent `format` and the whole
/// numbers 1 and 2 are known; `"2"`, `2.0` or `null` are later too.
bool _laterFormat(Object? json) =>
    json is Map &&
    json.containsKey('format') &&
    !switch (json['format']) {
      final int format =>
        format == sentItemFormat || format == sentItemListFormat,
      _ => false,
    };

/// Whether [json] says it is in [sentItemListFormat], the format of a
/// Checklist's or a Shopping List's file.
bool _listed(Object? json) =>
    json is Map && json['format'] == sentItemListFormat;

/// A file larger than this is no Sent Item: 16 MiB, room for its texts
/// and the sounds of one's own of its Rings ([maxSentSoundBytes]), twice
/// in base64 when it is encrypted (obf-1259).
const maxSentItemBytes = 1 << 24;

/// The most bytes of sounds of one's own a Sent Item carries, together
/// (obf-1259): a Ring whose sound would go beyond goes without it.
const maxSentSoundBytes = ownSoundMaxBytes;

/// The name a Sent Item written on [day] goes by. It says nothing of
/// what is in it.
String sentItemFileName(DateTime day) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'oldbrainfix-note-${day.year}-${two(day.month)}-${two(day.day)}'
      '.$sentItemExtension';
}

/// What a Sent Item's parts are bound to: the signature, the sealed
/// file and the content key sealed for each recipient.
abstract final class SentAs {
  static const signed = 'oldbrainfix:sent:';
  static const sealed = 'oldbrainfix:sent';
  static const key = 'oldbrainfix:sent-key';
}

/// The kind a cancellation says it is; an item says none.
const _cancelKind = 'cancel';

/// Field keys a Sent Item leaves in the log.
abstract final class SentKeys {
  /// On the sender's Note, one per sending Device: `sent:<device>` =
  /// `{"id":…,"version":…}`, so sending it again keeps its id.
  static const sentPrefix = 'sent:';

  static String sent(String device) => '$sentPrefix$device';

  /// On an accepted Note: `{"from":…,"id":…,"profile":…,"version":…}`,
  /// the sender's key (base64), the Sent Item's id, the id of the
  /// sender's Profile and the version accepted; on an accepted Routine:
  /// the id the sender's Routine has.
  static const received = 'received';
}

/// A file that is no Sent Item this app can read: no JSON, damaged, too
/// large, not signed by the key it names, or carrying a Profile that is
/// not bound to that key.
class NotASentItem implements Exception {
  const NotASentItem();

  @override
  String toString() => 'NotASentItem';
}

/// A Sent Item of a format a later version of the app writes (ADR 0034):
/// this app needs an update to open it.
class SentItemNeedsUpdate implements Exception {
  const SentItemNeedsUpdate();

  @override
  String toString() => 'SentItemNeedsUpdate';
}

/// A Sent Item whose id came here from another key: only its sender may
/// update or cancel it (ADR 0009).
class SentItemNotFromSender implements Exception {
  const SentItemNotFromSender();

  @override
  String toString() => 'SentItemNotFromSender';
}

/// A Sent Item encrypted to other Devices, not to this one.
class SentItemNotForUs implements Exception {
  const SentItemNotForUs();

  @override
  String toString() => 'SentItemNotForUs';
}

/// A Sent Item from a person the user blocked (ADR 0021): nothing of it
/// is shown or kept.
class SentItemFromBlocked implements Exception {
  const SentItemFromBlocked();

  @override
  String toString() => 'SentItemFromBlocked';
}

/// A Section of a Sent Item: its text, the format it is in and the
/// version of its structure (ADR 0018), and when it was captured.
class SentSection {
  final String text;
  final DateTime captured;
  final String format;
  final int version;

  const SentSection(
    this.text,
    this.captured, {
    this.format = TextFormats.plain,
    this.version = TextFormats.version,
  });
}

/// A Routine or Reminder of a Sent Item: the sender's id for it, its
/// schedule and its Ring (obf-1259).
class SentRoutine {
  final String id;
  final Schedule schedule;

  /// Its Ring; null for none, as from a version before.
  final RingCopy? ring;

  const SentRoutine(this.id, this.schedule, {this.ring});
}

/// A Line of a Sent Item's Checklist or Shopping List: the sender's id
/// for it, its text, whether it is under the Line above and whether it
/// shows checked; a Shopping List's Line instead has its reappear time,
/// is under none and arrives open.
class SentLine {
  final String id;
  final String text;
  final bool indent;
  final bool checked;

  /// How long it stays struck once checked; null for a Checklist's Line.
  final Reappear? reappear;

  const SentLine(
    this.id,
    this.text, {
    this.indent = false,
    this.checked = false,
    this.reappear,
  });
}

/// What a Sent Item holds, as signed.
class SentItem {
  /// The Sent Item's id: the same every time the same Device sends the
  /// same Note.
  final String id;

  /// How often it was sent, counting from 1.
  final int version;

  /// Whether it cancels the Sent Item of this id: the receiver may then
  /// move it to the trash. It still carries what the Note holds.
  final bool cancel;

  /// The sender's key record and their signed Profile, as it goes to
  /// other people.
  final KeyRecord from;
  final SignedProfile profile;

  final String text;

  /// The format [text] is in and the version of its structure (ADR 0018).
  final String textFormat;
  final int textVersion;
  final List<SentSection> sections;
  final List<SentRoutine> routines;

  /// The Lines of the Note's Checklist or Shopping List, in the order
  /// they show; null for a Note that is neither.
  final List<SentLine>? lines;

  /// Whether [lines] are a Shopping List's.
  final bool shopping;

  /// The fields of the Note's Login (obf-1200); null for a Note that is
  /// none. An older version leaves them and keeps the name and
  /// description, as it reads a Login (ADR 0064).
  final LoginFields? login;

  const SentItem({
    required this.id,
    required this.version,
    required this.from,
    required this.profile,
    required this.text,
    this.textFormat = TextFormats.plain,
    this.textVersion = TextFormats.version,
    this.sections = const [],
    this.routines = const [],
    this.lines,
    this.shopping = false,
    this.cancel = false,
    this.login,
  });

  /// What is signed: keys sorted, no spaces, the same from both cores. A
  /// Reminder has no rule; only a cancellation says its kind. Every text
  /// says its format, and the version of its structure when it is more
  /// than 1; a file without them is read as plain, version 1. A Shopping
  /// List's note says so under `list`, and each of its Lines its
  /// reappear time; a Login's its fields under `login`.
  String encode() => jsonEncode({
    'from': {'key': from.toJson(), 'profile': profile.toJson()},
    'id': id,
    if (cancel) 'kind': _cancelKind,
    'note': {
      'format': textFormat,
      if (lines case final lines?)
        'lines': [
          for (final l in lines)
            {
              if (l.checked) 'checked': true,
              'id': l.id,
              if (l.indent) 'indent': true,
              if (l.reappear case final r?) 'reappear': r.code,
              'text': l.text,
            },
        ],
      if (shopping && lines != null) 'list': _shoppingList,
      if (login case final login?) 'login': login.toJson(),
      'sections': [
        for (final s in sections)
          {
            'captured': s.captured.toUtc().toIso8601String(),
            'format': s.format,
            'text': s.text,
            if (s.version != TextFormats.version) 'v': s.version,
          },
      ],
      'text': text,
      if (textVersion != TextFormats.version) 'v': textVersion,
    },
    'routines': [
      for (final r in routines)
        {
          'id': r.id,
          if (r.ring case final ring? when !ring.later) 'ring': ring.toJson(),
          if (r.schedule.rule case final rule?) 'rule': rule.format(),
          'start': r.schedule.start.toString(),
          'times': r.schedule.times.join(','),
        },
    ],
    'version': version,
  });

  /// The item [text] holds; null when it is none.
  static SentItem? parse(String text) {
    try {
      final json = jsonDecode(text);
      if (json
          case {
            'from': {'key': final Object key, 'profile': final Object sender},
            'id': final String id,
            'note': {
              'sections': final List<Object?> sections,
              'text': final String body,
            },
            'routines': final List<Object?> routines,
            'version': final int version,
          }
          when id.isNotEmpty && version > 0) {
        final from = KeyRecord.fromJson(key);
        final profile = SignedProfile.fromJson(sender);
        if (from == null || profile == null) return null;
        final kind = json['kind'];
        if (kind != null && kind != _cancelKind) return null;
        final noteFormat = _format(json['note']);
        final noteVersion = _version(json['note']);
        if (noteFormat == null || noteVersion == null) return null;
        final parts = <SentSection>[];
        for (final s in sections) {
          if (s case {'captured': final String at, 'text': final String text}) {
            final captured = DateTime.tryParse(at);
            final format = _format(s);
            final version = _version(s);
            if (captured == null || format == null || version == null) {
              return null;
            }
            parts.add(
              SentSection(
                text,
                captured.toUtc(),
                format: format,
                version: version,
              ),
            );
          } else {
            return null;
          }
        }
        final list = _list(json['note']);
        if (list == null) return null;
        final lines = _lines(json['note'], shopping: list.$1);
        if (lines == null) return null;
        final login = _login(json['note']);
        if (login == null || (login.$1 != null && lines.$1 != null)) {
          return null;
        }
        final scheduled = <SentRoutine>[];
        for (final r in routines) {
          if (r is! Map) return null;
          if (r case {
            'id': final String rid,
            'start': final String start,
            'times': final String times,
          }) {
            final rule = r['rule'];
            if (rule != null && rule is! String) return null;
            final schedule = Routines.scheduleOf({
              RoutineKeys.start: start,
              RoutineKeys.times: times,
              RoutineKeys.rule: rule is String ? rule : null,
            });
            if (schedule == null) return null;
            final RingCopy? ring;
            if (r['ring'] case final json?) {
              ring = RingCopy.fromJson(json);
              if (ring == null) return null;
            } else {
              ring = null;
            }
            scheduled.add(SentRoutine(rid, schedule, ring: ring));
          } else {
            return null;
          }
        }
        return SentItem(
          id: id,
          version: version,
          from: from,
          profile: profile,
          text: body,
          textFormat: noteFormat,
          textVersion: noteVersion,
          sections: parts,
          routines: scheduled,
          lines: lines.$1,
          shopping: list.$1,
          cancel: kind == _cancelKind,
          login: login.$1,
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  /// Whether the note [json] is a Shopping List's, in a record; null when
  /// it names another list, or one without Lines.
  static (bool,)? _list(Object? json) {
    if (json is! Map || !json.containsKey('list')) return (false,);
    return json['list'] == _shoppingList && json.containsKey('lines')
        ? (true,)
        : null;
  }

  /// The Lines the note [json] carries, null in the record when it is no
  /// list; null when they are no Lines. Of two with one id, the first
  /// counts. A Shopping List's Line has its reappear time, one week
  /// ([Reappear.fallback]) when it says none or one not known here, is
  /// under none and arrives open.
  static (List<SentLine>?,)? _lines(Object? json, {required bool shopping}) {
    if (json is! Map || !json.containsKey('lines')) return (null,);
    final lines = json['lines'];
    if (lines is! List) return null;
    final out = <SentLine>[];
    final ids = <String>{};
    for (final l in lines) {
      if (l case {'id': final String id, 'text': final String text}) {
        final indent = l['indent'] ?? false;
        final checked = l['checked'] ?? false;
        if (indent is! bool || checked is! bool) return null;
        final reappear = l['reappear'];
        if (shopping && reappear != null && reappear is! String) return null;
        if (!ids.add(id)) continue;
        out.add(
          shopping
              ? SentLine(id, text, reappear: Reappear.read(reappear as String?))
              : SentLine(id, text, indent: indent, checked: checked),
        );
      } else {
        return null;
      }
    }
    return (out,);
  }

  /// The fields of a Login the note [json] carries, null in the record
  /// when it is none; null when they are no Login's fields
  /// ([LoginFields.fromJson]).
  static (LoginFields?,)? _login(Object? json) {
    if (json is! Map || json['login'] == null) return (null,);
    final login = LoginFields.fromJson(json['login']);
    return login == null ? null : (login,);
  }

  /// The format a text of [json] says it is in: plain when it says none,
  /// null when it is no text.
  static String? _format(Object? json) => switch (json) {
    {'format': final String format} => format,
    {'format': _} => null,
    _ => TextFormats.plain,
  };

  /// The version of the structure a text of [json] says it is stored in:
  /// 1 when it says none, null when it is no whole number from 1.
  static int? _version(Object? json) => switch (json) {
    {'v': final int v} when v >= 1 => v,
    {'v': _} => null,
    _ => TextFormats.version,
  };
}

/// Someone a Sent Item can be encrypted to: another person met through
/// a Shared Area, Pairing by invite or a Profile card, with the X25519
/// keys of every Device of theirs known here.
class Recipient {
  /// The person's id, or the Device's when no Shared Area names one.
  final String id;
  final String name;
  final List<Uint8List> keys;

  const Recipient({required this.id, required this.name, required this.keys});
}

/// Who a Sent Item can be encrypted to: the people of the Shared Areas,
/// the Devices paired by invite and every other person kept here whose
/// Profile binds a key pinned here, never this Device's own group nor a
/// blocked person added that way, each with the keys of their Devices
/// known here; by name. A person none of
/// whose keys is known is not listed: a file to them is signed only.
List<Recipient> sentItemRecipients(Store store) {
  final self = store.deviceId;
  bool own(String device) => device == self || store.isOwnDevice(device);
  final devices = <String, Set<String>>{};
  final names = <String, String>{};
  for (final area in store.judged.areas.keys) {
    for (final person in store.people(area)) {
      if (person.devices.any(own)) continue;
      devices.putIfAbsent(person.id, () => {}).addAll(person.devices);
      names.putIfAbsent(person.id, () => store.personShown(person.id).name);
    }
  }
  final grouped = {for (final ds in devices.values) ...ds};
  for (final paired in store.pairedDevices()) {
    if (!paired.shared || grouped.contains(paired.id)) continue;
    devices.putIfAbsent(paired.id, () => {}).add(paired.id);
    names.putIfAbsent(paired.id, () => paired.name);
  }
  // Everybody else kept here, a person added from a Profile card among
  // them (#107): the Devices pinned here that their Profile binds.
  final listed = {for (final ds in devices.values) ...ds};
  final people = {for (final id in devices.keys) store.resolvePerson(id)};
  final blocked = store.blockedIds;
  for (final person in store.keptPeople) {
    final id = store.resolvePerson(person.id);
    if (people.contains(id) || blocked.contains(id)) continue;
    final ds = [
      for (final d in store.pinnedDevicesOf(id))
        if (!own(d) && !listed.contains(d)) d,
    ];
    if (ds.isEmpty) continue;
    devices.putIfAbsent(id, () => {}).addAll(ds);
    names.putIfAbsent(id, () => store.personShown(id).name);
  }
  final recipients = <Recipient>[];
  for (final MapEntry(key: id, value: ds) in devices.entries) {
    final keys = [
      for (final d in ds.toList()..sort()) ?store.pinnedKey(d)?.record.boxKey,
    ];
    if (keys.isEmpty) continue;
    recipients.add(Recipient(id: id, name: names[id] ?? '', keys: keys));
  }
  recipients.sort((a, b) {
    final byName = a.name.compareTo(b.name);
    return byName != 0 ? byName : a.id.compareTo(b.id);
  });
  return recipients;
}

/// The Sent Item the Note [noteId] goes out as now: its text, the texts
/// of its Sections, its Routines and Reminders and the Lines of its
/// Checklist, or of its Shopping List those that show with their
/// reappear times, in their order on a UTC wall clock, under the id it went
/// out with from this Device before and the next version, or a new id.
/// Records the id and version on the Note, so sending it again keeps
/// them; a Note this Device may not change goes out under a new id each
/// time. With [cancel] it goes out as the cancellation of that id. It
/// carries the own Profile, which the app makes at its first start.
/// Only a link one of the user's own Devices wrote counts (ADR 0015).
/// A Note Hidden from AI is refused ([HiddenFromAiRefused], #267). A
/// Login carries its username and addresses, its password and one-time
/// code only with [secrets] (obf-1200), the person's answer to the
/// question the export asks.
SentItem sentItemOf(
  Store store,
  String noteId, {
  bool cancel = false,
  bool secrets = false,
}) {
  final notes = Notes(store);
  final note = notes.byId(noteId);
  if (note == null || note.isTrashed || note.isMerged) {
    throw ArgumentError.value(noteId, 'noteId', 'not a Note in the lists');
  }
  // A Note Hidden from AI goes to nobody, its cancellation neither, as it
  // carries the text again (#267).
  store.refuseHiddenFromAi(store.hiddenFromAiBy(noteId));
  final profile = SignedProfile.fromJson(store.ownProfileForOthers);
  if (profile == null) throw StateError('no own Profile to send with');
  final field = SentKeys.sent(store.deviceId);
  var id = '';
  var version = 1;
  try {
    if (jsonDecode(store.currentByOwn(noteId, field) ?? '')
        case {'id': final String held, 'version': final int was}
        when held.isNotEmpty) {
      id = held;
      version = was + 1;
    }
  } on FormatException {
    // Never sent from here.
  }
  if (id.isEmpty) id = Store.newId();
  if (store.mayChange(noteId)) {
    store.append(noteId, field, jsonEncode({'id': id, 'version': version}));
  }
  final routines = Routines(store).ofNote(noteId)
    ..sort((a, b) => a.id.compareTo(b.id));
  // Their sounds of one's own in this order, while they fit.
  final sent = <SentRoutine>[];
  var room = maxSentSoundBytes;
  for (final r in routines) {
    Uint8List? bytes;
    if (r.ownSound case final own?) {
      final held = store.sound(own.hash);
      if (held != null && held.length <= room) {
        bytes = held;
        room -= held.length;
      }
    }
    sent.add(SentRoutine(r.id, r.schedule, ring: RingCopy.of(r, bytes: bytes)));
  }
  final list = Checklists(store).byNote(noteId);
  final shopping = ShoppingLists(store).byNote(noteId, _sentWall);
  return SentItem(
    id: id,
    version: version,
    cancel: cancel,
    from: store.ownKeyRecord,
    profile: profile,
    text: _baked(note.text, note.textEditable, note.boxes),
    textFormat: note.textFormat,
    textVersion: note.textVersion,
    sections: [
      for (final s in notes.sections(noteId))
        if (s.text.trim().isNotEmpty)
          SentSection(
            _baked(s.text, s.textEditable, s.boxes),
            s.context.captured,
            format: s.textFormat,
            version: s.textVersion,
          ),
    ],
    routines: sent,
    lines: switch ((list, shopping)) {
      (final list?, _) => [
        for (final l in list.lines)
          SentLine(l.id, l.text, indent: l.inGroup, checked: l.checked),
      ],
      (_, final shopping?) => [
        for (final l in shopping.lines)
          SentLine(l.id, l.text, reappear: l.reappear),
      ],
      _ => null,
    },
    shopping: list == null && shopping != null,
    login: switch (NoteKinds(store).of(noteId) == NoteKind.login
        ? Logins(store).byNote(noteId)
        : null) {
      final login? => LoginFields.of(login, secrets: secrets),
      null => null,
    },
  );
}

/// The file [item] goes out as, signed by [key]: signed only when [to]
/// is empty, else encrypted to each of the X25519 keys [to]. The content
/// key, the nonces and the ephemeral keys come from [random] in this
/// order: content key, nonce of the content, then per recipient its
/// ephemeral secret and the nonce of its key; the fixture generator
/// hands in a counter. A file carrying a Checklist or a Shopping List
/// says it is in [sentItemListFormat].
Uint8List encodeSentItem(
  SentItem item,
  SigningKey key, {
  List<List<int>> to = const [],
  Uint8List Function(int length)? random,
}) {
  final bytesOf = random ?? secretBytes;
  final payload = item.encode();
  final listed = item.lines != null;
  final signed = utf8.encode(
    jsonEncode({
      if (listed) 'format': sentItemListFormat,
      'item': payload,
      'sig': key.sign(_signedBytes(payload)),
    }),
  );
  if (to.isEmpty) return signed;
  final content = bytesOf(areaKeyBytes);
  final sealed = seal(
    content,
    signed,
    aad: SentAs.sealed,
    nonce: bytesOf(sealNonceBytes),
  );
  final stanzas = <Map<String, Object?>>[];
  for (final recipient in to) {
    final ephemeral = bytesOf(boxKeyBytes);
    final public = boxPublicOf(ephemeral);
    final shared = x25519(ephemeral, recipient);
    if (shared == null) {
      throw ArgumentError.value(recipient, 'to', 'not a key to encrypt to');
    }
    stanzas.add({
      'eph': base64.encode(public),
      'key': base64.encode(
        seal(
          _wrapKey(shared, public, recipient),
          content,
          aad: SentAs.key,
          nonce: bytesOf(sealNonceBytes),
        ),
      ),
    });
  }
  return utf8.encode(
    jsonEncode({
      if (listed) 'format': sentItemListFormat,
      'sealed': base64.encode(sealed),
      'to': stanzas,
    }),
  );
}

/// Writes the file the Note [noteId] goes out as ([sentItemOf],
/// [encodeSentItem]): encrypted to the keys of [to], else signed only;
/// with [cancel] as its cancellation; a Login's password and one-time
/// code only with [secrets]. Remembers [to] as the person this Device
/// last sent the Note to, or forgets it for a file to anyone
/// ([lastSentTo]). Nothing goes out of a Legacy space in its owner's
/// name (obf-1202): a [StateError].
Uint8List sendNote(
  Store store,
  String noteId, {
  Recipient? to,
  bool cancel = false,
  bool secrets = false,
}) {
  if (store.isLegacySpace) {
    throw StateError('a Legacy space sends nothing');
  }
  final file = encodeSentItem(
    sentItemOf(store, noteId, cancel: cancel, secrets: secrets),
    store.signingKey,
    to: to?.keys ?? const [],
  );
  final key = '$sentToPrefix$noteId';
  if (to == null) {
    store.removeLocalSetting(key);
  } else {
    store.setLocalSetting(key, to.id);
  }
  return file;
}

/// Whom this Device last sent a Note to (#288): a local setting (ADR
/// 0008) `sentTo:<note id>` = the [Recipient.id], so no person's id
/// goes into the log; none after a file to anyone.
const sentToPrefix = 'sentTo:';

/// Whether this Device sent the Note [noteId] before, so sending it
/// again sends an update, or a cancellation. Only a link one of the
/// user's own Devices wrote counts (ADR 0015).
bool wasSent(Store store, String noteId) =>
    store.currentByOwn(noteId, SentKeys.sent(store.deviceId)) != null;

/// The [Recipient.id] of the person this Device last sent the Note
/// [noteId] to, for an update to start at (#288); null when it went to
/// anyone last, or when sending it now is no update ([wasSent]), so a
/// new send starts at nobody.
String? lastSentTo(Store store, String noteId) =>
    wasSent(store, noteId) ? store.localSetting('$sentToPrefix$noteId') : null;

/// Who a Sent Item opened here comes from, as far as this Device knows
/// their Profile (ADR 0017, #51).
enum SenderTrust {
  /// The user compared their Profile's short code in person, or it is
  /// the user's own.
  verified,

  /// Their Profile is kept here, bound to the key that signed the file,
  /// its short code not compared.
  known,

  /// Their Profile is not kept here.
  unknown,
}

/// What accepting a Sent Item opened here comes to.
enum SentItemState {
  /// Never accepted here: accepting makes a new Note in Unsorted.
  fresh,

  /// A newer version of one accepted here: accepting applies its
  /// [SentItemChanges] to that Note, wherever it is filed.
  update,

  /// The cancellation of one accepted here: accepting moves that Note to
  /// the trash with its Routines and Reminders, alarms off.
  cancel,

  /// This version or a newer one was accepted here: nothing to do.
  upToDate,

  /// The cancellation of nothing accepted here, or of a Note already in
  /// the trash: nothing to do.
  nothingToCancel,
}

/// A Line of a Checklist an update gives another text: the one here, its
/// text now and the one it gets.
class SentRename {
  final String line;
  final String before;
  final String after;

  const SentRename(this.line, this.before, this.after);
}

/// A Routine or Reminder an update gives another schedule: the one
/// here, its schedule now and the one it gets.
class SentReschedule {
  final String routine;
  final Schedule before;
  final Schedule after;

  const SentReschedule(this.routine, this.before, this.after);
}

/// A Routine or Reminder an update gives another Ring (obf-1259): the
/// one here, its schedule, the sender's id for it, and the parts it
/// changes, only those the receiver left as the sender sent them last.
class SentRering {
  final String routine;
  final Schedule schedule;
  final String from;

  /// The parts it changes by their fields, [RoutineKeys.sound],
  /// [RoutineKeys.renag] or [RoutineKeys.escalation], to the values the
  /// log gets, null for none.
  final Map<String, String?> parts;

  /// The Ring they come from, with the bytes of a sound of one's own.
  final RingCopy ring;

  const SentRering(
    this.routine,
    this.schedule,
    this.from,
    this.parts,
    this.ring,
  );
}

/// What applying an update changes on the Note accepted before. What the
/// receiver added stays: their Sections, Routines and Reminders, Done
/// marks, Importance and where the Note is filed, and every part of a
/// Ring they changed (obf-1259).
class SentItemChanges {
  /// The Note's text here, when the update replaces it: only when the
  /// sender changed theirs since.
  final String? textBefore;

  /// Whether the text here was changed here since it came, so the
  /// update replaces the receiver's own change.
  final bool textEdited;

  /// Sections the sender added since; none is ever taken away.
  final List<SentSection> sectionsAdded;
  final List<SentReschedule> rescheduled;

  /// The sender's Routines and Reminders here whose Ring changes.
  final List<SentRering> rerung;
  final List<SentRoutine> routinesAdded;

  /// The sender's Routines and Reminders here that they took away: they
  /// go to the trash, restorable.
  final List<Routine> routinesRemoved;

  /// Whether the Note is in the trash here: applying brings it back.
  final bool restores;

  /// Whether the Note becomes a Checklist here, with the Lines of
  /// [linesAdded].
  final bool makesChecklist;

  /// Whether the Note becomes a Shopping List here, with the Lines of
  /// [linesAdded].
  final bool makesShoppingList;

  /// Whether the Note becomes a plain Note again here: the sender's is
  /// no list, and no Line of the receiver's own is left.
  final bool makesPlain;

  /// The sender's Lines not here yet, added at the end in their order.
  final List<SentLine> linesAdded;

  /// The sender's Lines here whose text the sender changed since.
  final List<SentRename> linesRenamed;

  /// The sender's Lines here that they took away: deleted, restorable.
  final List<Line> linesRemoved;

  const SentItemChanges({
    this.textBefore,
    this.textEdited = false,
    this.sectionsAdded = const [],
    this.rescheduled = const [],
    this.rerung = const [],
    this.routinesAdded = const [],
    this.routinesRemoved = const [],
    this.restores = false,
    this.makesChecklist = false,
    this.makesShoppingList = false,
    this.makesPlain = false,
    this.linesAdded = const [],
    this.linesRenamed = const [],
    this.linesRemoved = const [],
  });

  /// Whether nothing but the version changes.
  bool get isEmpty =>
      textBefore == null &&
      sectionsAdded.isEmpty &&
      rescheduled.isEmpty &&
      rerung.isEmpty &&
      routinesAdded.isEmpty &&
      routinesRemoved.isEmpty &&
      !restores &&
      !makesChecklist &&
      !makesShoppingList &&
      !makesPlain &&
      linesAdded.isEmpty &&
      linesRenamed.isEmpty &&
      linesRemoved.isEmpty;
}

/// A Sent Item opened here, to preview.
class OpenedSentItem extends ReceivedSentItem {
  final SentItem item;

  /// Whether it came encrypted to this Device.
  final bool encrypted;

  /// The sender's Profile as the file carries it, the name sanitised
  /// and the picture made again, and its short code.
  final Profile sender;
  final String code;
  final SenderTrust trust;

  /// The Note it was accepted as before, if it was, in the trash too.
  final String? accepted;

  /// What accepting it comes to.
  final SentItemState state;

  /// What an update changes; null for anything else.
  final SentItemChanges? changes;

  const OpenedSentItem({
    required this.item,
    required this.encrypted,
    required this.sender,
    required this.code,
    required this.trust,
    required this.accepted,
    this.state = SentItemState.fresh,
    this.changes,
  });
}

/// Reads the Sent Item in [bytes]: decrypts it when it is encrypted,
/// checks the signature over it and what accepting it would do here.
/// Throws [NotASentItem] for a file that is none, damaged, not signed by
/// the key it names or with a Profile not bound to that key,
/// [SentItemNeedsUpdate] for one of a later format, [SentItemNotForUs] for one encrypted to other
/// Devices, [SentItemFromBlocked] for one from a person the user blocked
/// (ADR 0021), before anything of it is shown, and [SentItemNotFromSender]
/// for one whose id came here from another key (ADR 0009).
OpenedSentItem openSentItem(Store store, List<int> bytes) {
  final (:item, :encrypted, :sender) = _read(store, bytes);
  final held = _held(store, item);
  final (state, changes) = _judge(store, item, held);
  return OpenedSentItem(
    item: item,
    encrypted: encrypted,
    sender: sender.profile,
    code: sender.code,
    trust: sender.verified
        ? SenderTrust.verified
        : sender.kept
        ? SenderTrust.known
        : SenderTrust.unknown,
    accepted: held?.note,
    state: state,
    changes: changes,
  );
}

/// What the file [bytes] holds, decrypted and checked as [openSentItem]
/// checks it, with the sender's Profile; what accepting it would do is
/// not judged. Throws as [openSentItem] does, but for
/// [SentItemNotFromSender].
({SentItem item, bool encrypted, SentProfile sender}) _read(
  Store store,
  List<int> bytes,
) {
  if (bytes.length > maxSentItemBytes) throw const NotASentItem();
  final outer = _json(bytes);
  if (_laterFormat(outer)) throw const SentItemNeedsUpdate();
  var encrypted = false;
  var signed = outer;
  if (outer case {'sealed': final String sealed, 'to': final List<Object?> to}
      when _inFormat(outer)) {
    final inner = _open(store, sealed, to);
    if (inner == null) throw const SentItemNotForUs();
    signed = _json(inner);
    if (_laterFormat(signed)) throw const SentItemNeedsUpdate();
    encrypted = true;
  }
  if (signed case {'item': final String payload, 'sig': final String sig}
      when _inFormat(signed)) {
    final item = SentItem.parse(payload);
    // Lines come in format 2 only, and a file in format 2 carries them
    // (ADR 0030).
    final listed = item?.lines != null;
    if (item == null ||
        listed != _listed(signed) ||
        (encrypted && listed != _listed(outer)) ||
        !item.from.valid ||
        !verifySignature(item.from.publicKey, _signedBytes(payload), sig)) {
      throw const NotASentItem();
    }
    final sender = store.sentItemProfile(
      item.profile.toJson(),
      item.from.publicKey,
    );
    if (sender == null) throw const NotASentItem();
    if (_fromBlocked(store, item)) throw const SentItemFromBlocked();
    return (item: item, encrypted: encrypted, sender: sender);
  }
  throw const NotASentItem();
}

// ------------------------------------------------- a stranger's Sent Item

/// The kind of pending set a stranger's Sent Item is held in (ADR 0022).
const sentItemPendingKind = 'sent-item';

/// What [receiveSentItem] came to: a preview as [openSentItem] gives it,
/// or a stranger's Sent Item held until "Show".
sealed class ReceivedSentItem {
  const ReceivedSentItem();
}

/// A Sent Item from a stranger, a person whose Profile is not kept here
/// ([SenderTrust.unknown]), held as Pending Changes until the user asks
/// to see it (#91, ADR 0022): it shows only who it is from, nothing of
/// what it holds, not the sender's picture either.
/// [showHeldSentItem] opens it; [acceptHeldSentItem] accepts it and
/// [PendingChanges.declinePending] declines it, before "Show" too.
class HeldSentItem extends ReceivedSentItem {
  /// The pending set it is held in.
  final String id;

  /// The sender's Profile as the file carries it: its id and its name,
  /// sanitised, without the picture.
  final Profile sender;

  /// When it came here.
  final DateTime held;

  const HeldSentItem({
    required this.id,
    required this.sender,
    required this.held,
  });
}

/// Reads the Sent Item in [bytes] as [openSentItem] does and returns its
/// preview, unless it comes from a stranger ([SenderTrust.unknown]): that
/// one is held as a pending set, never shown, and returned as a
/// [HeldSentItem], so nothing of it shows before "Show" and it waits
/// through a restart. The same item received again is the one held
/// already. Throws as [openSentItem] does.
ReceivedSentItem receiveSentItem(Store store, List<int> bytes) {
  final opened = openSentItem(store, bytes);
  if (opened.trust != SenderTrust.unknown) return opened;
  final signed = opened.item.encode();
  for (final set in _heldSets(store)) {
    if (_readHeld(store, set)?.item.encode() == signed) {
      return _heldOf(set, opened.sender);
    }
  }
  final id = store.openPending(
    sentItemPendingKind,
    shown: false,
    payload: base64.encode(bytes),
  );
  final set = store.pendingSet(id) ?? (throw StateError('no pending set $id'));
  return _heldOf(set, opened.sender);
}

/// The strangers' Sent Items held here, the oldest first, those a restart
/// left too; one that no longer reads, as from a person blocked since,
/// is left out.
List<HeldSentItem> heldSentItems(Store store) => [
  for (final set in _heldSets(store))
    if (_readHeld(store, set) case final read?)
      _heldOf(set, read.sender.profile),
];

/// The stranger's Sent Item held as the pending set [id]; null when it is
/// gone, accepted or declined, or no longer reads.
HeldSentItem? heldSentItem(Store store, String id) {
  final set = _heldSet(store, id);
  if (set == null) return null;
  final read = _readHeld(store, set);
  return read == null ? null : _heldOf(set, read.sender.profile);
}

/// "Show" on the stranger's Sent Item held as [id]: its preview, as
/// [openSentItem] gives it, judged against the log now. It stays held,
/// for Accept or Decline. Null when it is gone. Throws as [openSentItem]
/// does; one from a person blocked since is declined first.
OpenedSentItem? showHeldSentItem(Store store, String id) {
  final set = _heldSet(store, id);
  if (set == null) return null;
  return _openHeld(store, set);
}

/// Accepts the stranger's Sent Item held as [id], before "Show" too, as
/// [acceptSentItem] accepts it, judged against the log now: the item is
/// written and the Accept marked in one transaction, and the set is gone
/// after. Returns what [acceptSentItem] does. Throws a [StateError] when
/// the set is gone, and otherwise as [openSentItem]; one from a person
/// blocked since is declined first.
String? acceptHeldSentItem(Store store, String id, {bool verified = false}) {
  final set =
      _heldSet(store, id) ?? (throw StateError('no held Sent Item $id'));
  final opened = _openHeld(store, set);
  return _accept(store, opened.item, verified: verified, pending: id);
}

/// "Decline and block" on the stranger's Sent Item held as [id], before
/// "Show" too: declines it and blocks its sender as
/// [blockSentItemSender] does, with the same [StateError] before anything
/// changes when blocking leaves Areas not to be left. Returns whether
/// anybody was blocked; the item is declined either way.
bool blockHeldSentItemSender(
  Store store,
  String id, {
  bool leaveAreas = false,
}) {
  final set = _heldSet(store, id);
  if (set == null) return false;
  final read = _readHeld(store, set);
  var blocked = false;
  if (read != null) {
    blocked = _blockSender(
      store,
      read.sender.profile.id,
      read.sender.code,
      read.item.profile,
      leaveAreas: leaveAreas,
    );
  }
  store.declinePending(id);
  return blocked;
}

/// Deletes every stranger's Sent Item held here from a person the user
/// blocked (ADR 0021): their Profile's id is blocked, or one of their
/// Devices signed it. Returns whether any went.
bool dropHeldFromBlocked(Store store) {
  var dropped = false;
  for (final set in _heldSets(store)) {
    try {
      _readSet(store, set);
    } on SentItemFromBlocked {
      store.forgetPendingSet(set.id);
      dropped = true;
    } on Exception {
      // Not this rule's to judge.
    }
  }
  return dropped;
}

/// The pending sets holding strangers' Sent Items, as their files hold
/// them now, the oldest first.
Iterable<PendingSet> _heldSets(Store store) =>
    store.pendingSets.where((s) => s.kind == sentItemPendingKind);

/// The pending set [id] when it holds a stranger's Sent Item.
PendingSet? _heldSet(Store store, String id) => switch (store.pendingSet(id)) {
  final set? when set.kind == sentItemPendingKind => set,
  _ => null,
};

HeldSentItem _heldOf(PendingSet set, Profile sender) => HeldSentItem(
  id: set.id,
  sender: Profile(id: sender.id, name: sender.name, version: sender.version),
  held: set.made,
);

/// What the held [set] holds, read as [_read] reads it.
({SentItem item, bool encrypted, SentProfile sender}) _readSet(
  Store store,
  PendingSet set,
) {
  final Uint8List bytes;
  try {
    bytes = base64.decode(set.payload ?? '');
  } on FormatException {
    throw const NotASentItem();
  }
  return _read(store, bytes);
}

/// [_readSet], null for a set that does not read.
({SentItem item, bool encrypted, SentProfile sender})? _readHeld(
  Store store,
  PendingSet set,
) {
  try {
    return _readSet(store, set);
  } on Exception {
    return null;
  }
}

/// The held [set] opened as [openSentItem] opens it; one from a person
/// blocked since is declined, and [SentItemFromBlocked] thrown.
OpenedSentItem _openHeld(Store store, PendingSet set) {
  try {
    return openSentItem(store, base64.decode(set.payload ?? ''));
  } on SentItemFromBlocked {
    store.declinePending(set.id);
    rethrow;
  } on FormatException {
    throw const NotASentItem();
  }
}

/// Whether [bytes] look like a Sent Item rather than a bundle: a JSON
/// object, where a bundle is a zip.
bool looksLikeSentItem(List<int> bytes) {
  for (final b in bytes) {
    if (b == 0x20 || b == 0x09 || b == 0x0a || b == 0x0d) continue;
    return b == 0x7b; // {
  }
  return false;
}

/// The Note [item] was accepted as here before, from the same key, in
/// the trash or merged too: the newest of them; null when there is none.
/// Throws [SentItemNotFromSender] when its id came here from another key
/// only.
String? acceptedNote(Store store, SentItem item) => _held(store, item)?.note;

/// Accepts [item] as [openSentItem] judged it ([SentItemState]): a new
/// Note of this Device's in Unsorted, captured now, with the Sections and
/// the Routines and Reminders it holds, their alarms on; for an update,
/// its changes applied to the Note accepted before ([SentItemChanges]);
/// for a cancellation, that Note moved to the trash with its Routines and
/// Reminders. The Note and its Routines keep the Sent Item's id, version
/// and sender's key, and the sender's id for each Routine, so a later
/// version can be recognised. The sender's Profile is kept and bound to
/// the key that signed the file, or a newer record of it replaces the
/// one kept (ADR 0017); with [verified] the user compared its short code
/// in person ([People.verifyPerson]). Returns the Note it is held as;
/// null when there was nothing to cancel. Throws [SentItemNotFromSender]
/// and [SentItemFromBlocked] as [openSentItem] does.
String? acceptSentItem(Store store, SentItem item, {bool verified = false}) =>
    _accept(store, item, verified: verified);

/// [acceptSentItem], all of it written in one transaction; with [pending]
/// the Accept of that pending set is marked in the same one (ADR 0022)
/// and the set is gone after, whatever accepting came to.
String? _accept(
  Store store,
  SentItem item, {
  required bool verified,
  String? pending,
}) {
  if (_fromBlocked(store, item)) throw const SentItemFromBlocked();
  final held = _held(store, item);
  final (state, changes) = _judge(store, item, held);
  final now = store.clock().toUtc();
  String? write() {
    switch ((state, held, changes)) {
      case (SentItemState.fresh, _, _):
        return _acceptNew(store, item);
      case (SentItemState.update, final held?, final changes?):
        _apply(store, held.note, item, changes, now);
        return held.note;
      case (SentItemState.cancel, final held?, _):
        _cancel(store, held.note, item, now);
        return held.note;
      default:
        return null;
    }
  }

  final writes = switch (state) {
    SentItemState.fresh || SentItemState.update || SentItemState.cancel => true,
    SentItemState.upToDate || SentItemState.nothingToCancel => false,
  };
  var note = state == SentItemState.upToDate ? held?.note : null;
  if (writes || pending != null) {
    note = store.batch(() {
      final written = writes ? write() : note;
      if (pending != null) {
        // A restart before the file is gone finds it accepted.
        store.setLocalSetting(
          '${Store.acceptedPendingPrefix}$pending',
          'accepted',
        );
      }
      return written;
    });
  }
  if (pending != null) store.forgetPendingSet(pending);
  // The bytes of a sound of one's own a changed Ring let go.
  if (writes &&
      (changes?.rerung.any((r) => r.parts.containsKey(RoutineKeys.sound)) ??
          false)) {
    store.dropRemovedBlobs();
  }
  if (writes && note != null) _keepSender(store, item, verified: verified);
  return note;
}

/// Whether [item] comes from a person the user blocked: its Profile's id
/// is blocked, or it is signed by a blocked person's Device.
bool _fromBlocked(Store store, SentItem item) {
  final id = Profile.parse(item.profile.record)?.id;
  if (id != null && store.isBlocked(id)) return true;
  return store.blockedDevices().contains(item.from.device);
}

/// "Decline and block" on the preview of [opened] (#90): keeps nothing of
/// the item and blocks its sender ([Blocks.blockPerson]), keeping their
/// Profile without its picture so the "Blocked" list names them. With
/// [leaveAreas] as there, and the same [StateError] before anything is
/// kept. Returns false, blocking nobody, for the own
/// Profile's id and for an id kept here under another first key: a
/// copied id would block whoever the Profile kept here is.
bool blockSentItemSender(
  Store store,
  OpenedSentItem opened, {
  bool leaveAreas = false,
}) => _blockSender(
  store,
  opened.sender.id,
  opened.code,
  opened.item.profile,
  leaveAreas: leaveAreas,
);

/// Blocks the sender [id] of a Sent Item carrying [profile], whose short
/// code is [code], as [blockSentItemSender] says.
bool _blockSender(
  Store store,
  String id,
  String code,
  SignedProfile profile, {
  required bool leaveAreas,
}) {
  if (store.isOwnPerson(id)) return false;
  final kept = store.personCode(id);
  if (kept != null && kept != code) return false;
  if (!leaveAreas && store.areasToLeaveForBlocking(id).isNotEmpty) {
    throw StateError('blocking $id leaves the Areas they manage');
  }
  store.takePeople([profile.toJson()]);
  store.blockPerson(id, leaveAreas: leaveAreas);
  return true;
}

/// Keeps the sender's Profile [item] carries, through the same path as
/// the Profiles of a Shared Area, and marks it verified with [verified].
void _keepSender(Store store, SentItem item, {required bool verified}) {
  store.takePeople([item.profile.toJson()]);
  final id = Profile.parse(item.profile.record)?.id;
  if (!verified || id == null) return;
  store.verifyPerson(
    id,
    profileShortCode(id, base64.decode(item.profile.first)),
  );
}

/// The Note a Sent Item was accepted as here and the version it holds.
typedef _Held = ({String note, int version});

/// The Note [item] was accepted as here from the same key, in the trash
/// or merged too, the newest of them, with the version it holds. Throws
/// [SentItemNotFromSender] when only another key's Sent Item has its id.
/// Only a link one of the user's own Devices wrote counts (ADR 0015).
_Held? _held(Store store, SentItem item) {
  final from = base64.encode(item.from.publicKey);
  final notes = Notes(store);
  final own = <String, bool>{};
  _Held? found;
  DateTime? newest;
  var foreign = false;
  for (final id in store.entitiesOfType(NoteKeys.typeNote)) {
    final link = _received(store.currentByOwn(id, SentKeys.received, own));
    if (link == null || link.id != item.id) continue;
    if (link.from != from) {
      foreign = true;
      continue;
    }
    final note = notes.byId(id);
    if (note == null) continue;
    if (newest == null || note.captured.isAfter(newest)) {
      newest = note.captured;
      found = (note: id, version: link.version);
    }
  }
  if (found == null && foreign) throw const SentItemNotFromSender();
  return found;
}

/// What accepting [item] comes to, with the Note it was accepted as
/// before [held], and for an update what it changes.
(SentItemState, SentItemChanges?) _judge(
  Store store,
  SentItem item,
  _Held? held,
) {
  if (held == null) {
    return (
      item.cancel ? SentItemState.nothingToCancel : SentItemState.fresh,
      null,
    );
  }
  if (item.version <= held.version) return (SentItemState.upToDate, null);
  final trashed = Notes(store).byId(held.note)?.isTrashed ?? false;
  if (item.cancel) {
    return (
      trashed ? SentItemState.nothingToCancel : SentItemState.cancel,
      null,
    );
  }
  return (SentItemState.update, _changes(store, held.note, item, trashed));
}

/// [text] as a Sent Item carries it: each of its [boxes] in the glyph
/// of its current state, its id kept, so the receiver starts from the
/// sender's states and the same boxes take the later ones (ADR 0035); a
/// text that is not [editable] here as it is.
String _baked(String text, bool editable, List<ShownBox> boxes) => editable
    ? TextBoxes.baked(text, {for (final b in boxes) b.id: ?b.last})
    : text;

/// What the update [item] changes on the Note [noteId]: its text when the
/// sender changed theirs, the Sections not here yet (by when they were
/// captured), and the sender's Routines and Reminders, known by the
/// sender's id for each, rescheduled, added or taken away. Those the
/// receiver put in the trash on their own stay there, untouched; when
/// the Note is in the trash ([restores]) those that went with it count.
/// The sender's Lines, known by the sender's id for each, are added,
/// renamed when the sender changed their text since, or taken away; the
/// Note follows the sender into a Checklist or a Shopping List, and out
/// of one once no Line of the receiver's own is left. A Tally here takes
/// none of it, nor a list of the other kind.
SentItemChanges _changes(
  Store store,
  String noteId,
  SentItem item,
  bool restores,
) {
  final notes = Notes(store);
  final text = StoredText.read(store.current(noteId, NoteKeys.text));
  final incoming = StoredText.of(item.textFormat, item.text, item.textVersion);
  final sent = _lastSentText(store, noteId);
  final edited = sent == null || text != sent;
  // A text here in a format this version does not know, other than the
  // one the sender sent last, is never overwritten (ADR 0018).
  final changed =
      incoming != text &&
      (sent == null || incoming != sent) &&
      (text.editable || !edited);
  final here = {
    for (final s in notes.sections(noteId))
      s.context.captured.toUtc().microsecondsSinceEpoch,
  };
  final routines = Routines(store);
  final theirs = <String, Routine>{};
  // Those whose schedule needs a newer version of the app: neither
  // changed nor added again (ADR 0034).
  final newer = <String>{};
  final own = <String, bool>{};
  for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort()) {
    if (store.current(id, RoutineKeys.note) != noteId) continue;
    final from = store.currentByOwn(id, SentKeys.received, own);
    if (from == null) continue;
    if (routines.newerById(id) != null) newer.add(from);
    final routine = routines.byId(id);
    if (routine == null) continue;
    theirs.putIfAbsent(from, () => routine);
  }
  bool live(Routine r) => !r.isTrashed || (restores && r.trashedWith == noteId);
  final rescheduled = <SentReschedule>[];
  final added = <SentRoutine>[];
  for (final r in item.routines) {
    final held = theirs[r.id];
    if (held == null) {
      if (!newer.contains(r.id)) added.add(r);
    } else if (live(held) && !_sameSchedule(held.schedule, r.schedule)) {
      rescheduled.add(SentReschedule(held.id, held.schedule, r.schedule));
    }
  }
  // A Ring's parts the receiver left as the sender sent them last take
  // the sender's; those they changed stay (obf-1259). A Ring of a later
  // version, here or in the file, is left alone.
  final rerung = <SentRering>[];
  for (final r in item.routines) {
    final held = theirs[r.id];
    final ring = r.ring ?? const RingCopy();
    if (held == null || !live(held) || held.ringNewer || ring.later) continue;
    final current = store.currentFields(held.id);
    final sent = _lastSentParts(store, held.id);
    final parts = <String, String?>{
      for (final MapEntry(key: field, value: incoming) in ring.parts.entries)
        if (incoming != current[field] && current[field] == sent[field])
          field: incoming,
    };
    if (parts.isNotEmpty) {
      rerung.add(SentRering(held.id, held.schedule, r.id, parts, ring));
    }
  }
  final kept = {for (final r in item.routines) r.id};
  final lists = _listChanges(store, noteId, item);
  return SentItemChanges(
    textBefore: changed ? text.text : null,
    textEdited: changed && sent != null && text != sent,
    sectionsAdded: [
      for (final s in item.sections)
        if (!here.contains(s.captured.toUtc().microsecondsSinceEpoch)) s,
    ],
    rescheduled: rescheduled,
    rerung: rerung,
    routinesAdded: added,
    routinesRemoved: [
      for (final MapEntry(key: from, value: r) in theirs.entries)
        if (!kept.contains(from) && live(r)) r,
    ],
    restores: restores,
    makesChecklist: lists.makesChecklist,
    makesShoppingList: lists.makesShoppingList,
    makesPlain: lists.makesPlain,
    linesAdded: lists.added,
    linesRenamed: lists.renamed,
    linesRemoved: lists.removed,
  );
}

/// The list the Note [noteId] is here: which one, its making and its
/// Lines, a Shopping List's gone ones too; null for a Note that is none.
({bool shopping, String making, List<Line> lines})? _listHere(
  Store store,
  String noteId,
) {
  if (Checklists(store).byNote(noteId) case final list?) {
    return (shopping: false, making: list.making, lines: list.lines);
  }
  if (ShoppingLists(store).byNote(noteId, _sentWall) case final list?) {
    return (
      shopping: true,
      making: list.making,
      lines: [
        for (final l in [...list.lines, ...list.gone])
          Line(
            id: l.id,
            noteId: l.noteId,
            text: l.text,
            checked: l.struck,
            checkedAt: l.checkedAt,
            parent: null,
            order: l.order,
          ),
      ],
    );
  }
  return null;
}

/// What the update [item] changes on the Checklist or Shopping List of
/// the Note [noteId], as [_changes] says. A list here of another kind
/// than the sender's stays as it is.
({
  bool makesChecklist,
  bool makesShoppingList,
  bool makesPlain,
  List<SentLine> added,
  List<SentRename> renamed,
  List<Line> removed,
})
_listChanges(Store store, String noteId, SentItem item) {
  const none = (
    makesChecklist: false,
    makesShoppingList: false,
    makesPlain: false,
    added: <SentLine>[],
    renamed: <SentRename>[],
    removed: <Line>[],
  );
  // The receiver's Tally stays one.
  if (Tallies(store).isTally(noteId)) return none;
  final here = _listHere(store, noteId);
  final theirs = <String, Line>{};
  final own = <String, bool>{};
  for (final l in here?.lines ?? const <Line>[]) {
    final from = store.currentByOwn(l.id, SentKeys.received, own);
    if (from != null) theirs.putIfAbsent(from, () => l);
  }
  final lines = item.lines;
  if (lines == null) {
    if (here == null) return none;
    final removed = theirs.values.toList();
    return (
      makesChecklist: false,
      makesShoppingList: false,
      makesPlain: removed.isNotEmpty && removed.length == here.lines.length,
      added: <SentLine>[],
      renamed: <SentRename>[],
      removed: removed,
    );
  }
  if (here != null && here.shopping != item.shopping) return none;
  final added = <SentLine>[];
  final renamed = <SentRename>[];
  for (final l in lines) {
    final held = theirs[l.id];
    if (held == null) {
      added.add(l);
      continue;
    }
    final incoming = StoredText.plain(l.text);
    final sent = _lastSentText(store, held.id);
    if (incoming !=
            StoredText.read(store.current(held.id, ChecklistKeys.text)) &&
        (sent == null || incoming != sent)) {
      renamed.add(SentRename(held.id, held.text, l.text));
    }
  }
  final kept = {for (final l in lines) l.id};
  return (
    makesChecklist: here == null && !item.shopping,
    makesShoppingList: here == null && item.shopping,
    makesPlain: false,
    added: added,
    renamed: renamed,
    removed: [
      for (final MapEntry(key: from, value: l) in theirs.entries)
        if (!kept.contains(from)) l,
    ],
  );
}

/// The text the sender last sent for the Note or Line [noteId]: the
/// newest text written with its link, as accepting and applying write
/// both at once; null when there is none. Only what one's own Devices
/// wrote counts.
StoredText? _lastSentText(Store store, String noteId) {
  final last = _lastSent(store, noteId, const [NoteKeys.text])[NoteKeys.text];
  return last == null ? null : StoredText.read(last.value);
}

/// The parts of the Ring the sender last sent for the Routine [id], as
/// [_lastSentText] finds a text: each the newest value written with its
/// link, null when none was (obf-1259).
Map<String, String?> _lastSentParts(Store store, String id) => {
  for (final MapEntry(:key, :value) in _lastSent(
    store,
    id,
    const RingCopy().parts.keys,
  ).entries)
    key: value.value,
};

/// The newest entry of each of [fields] of [id] written with its link,
/// at the moment of a [SentKeys.received] entry, by one of the user's own
/// Devices; absent for a field none was written of.
Map<String, Entry> _lastSent(Store store, String id, Iterable<String> fields) {
  final history = store.history(id);
  final own = <String, bool>{};
  bool byOwn(Entry e) =>
      own.putIfAbsent(e.device, () => store.writtenByOwn(e.device));
  final linked = {
    for (final e in history)
      if (e.field == SentKeys.received && byOwn(e))
        e.date.microsecondsSinceEpoch,
  };
  final wanted = fields.toSet();
  final last = <String, Entry>{};
  for (final e in history) {
    if (!wanted.contains(e.field) ||
        !linked.contains(e.date.microsecondsSinceEpoch) ||
        !byOwn(e)) {
      continue;
    }
    final before = last[e.field];
    if (before == null || !e.date.isBefore(before.date)) last[e.field] = e;
  }
  return last;
}

bool _sameSchedule(Schedule a, Schedule b) =>
    a.start == b.start &&
    a.times.join(',') == b.times.join(',') &&
    a.rule?.format() == b.rule?.format();

/// The link an accepted Note keeps to [item].
String _link(SentItem item) => jsonEncode({
  'from': base64.encode(item.from.publicKey),
  'id': item.id,
  'profile': Profile.parse(item.profile.record)?.id ?? '',
  'version': item.version,
});

/// A new Note of this Device's in Unsorted for [item], captured now.
String _acceptNew(Store store, SentItem item) {
  final id = 'note:${Store.newId()}';
  final now = store.clock().toUtc();
  store.append(id, NoteKeys.type, NoteKeys.typeNote, date: now);
  store.append(id, NoteKeys.captured, now.toIso8601String(), date: now);
  store.append(id, NoteKeys.text, _stored(item), date: now);
  store.append(id, SentKeys.received, _link(item), date: now);
  for (final s in item.sections) {
    _writeSection(store, id, s);
  }
  // Written as they are, not spawned: the Note stays in Unsorted.
  for (final r in item.routines) {
    _writeRoutine(store, id, r, now);
  }
  if (item.lines case final lines?) {
    if (item.shopping) {
      _writeShoppingList(store, id, lines, now);
    } else {
      _writeChecklist(store, id, lines);
    }
  }
  // A Login with what it holds; an update leaves its fields as they are
  // here (obf-1200).
  item.login?.writeTo(store, id);
  return id;
}

/// Makes the Note [noteId] a Checklist of [lines], knowing the sender's
/// id for each; not spawned, so a new Note stays in Unsorted.
void _writeChecklist(Store store, String noteId, List<SentLine> lines) {
  final making = Store.newId();
  store.append(noteId, ChecklistKeys.kind, ChecklistKeys.kindOf(making));
  _writeLines(store, noteId, making, lines, after: '', first: true);
}

/// Makes the Note [noteId] a Shopping List of [lines], all open, knowing
/// the sender's id for each; not spawned, so a new Note stays in
/// Unsorted.
void _writeShoppingList(
  Store store,
  String noteId,
  List<SentLine> lines,
  DateTime now,
) {
  final making = Store.newId();
  store.append(noteId, ChecklistKeys.kind, ShoppingKeys.kindOf(making));
  _writeShoppingLines(store, noteId, making, lines, after: '', date: now);
}

/// Writes [lines] into the making [making] of the Shopping List [noteId],
/// open, with their reappear times, placed after the key [after] in their
/// order, so they show in that order after the Lines there were. All
/// are written at [date].
void _writeShoppingLines(
  Store store,
  String noteId,
  String making,
  List<SentLine> lines, {
  required String after,
  required DateTime date,
}) {
  var key = after;
  for (final l in lines) {
    key = LineOrder.after(key);
    final id = writeLine(
      store,
      noteId,
      making,
      text: l.text,
      order: key,
      received: l.id,
      date: date,
    );
    store.append(
      id,
      ShoppingKeys.reappear,
      (l.reappear ?? Reappear.fallback).code,
      date: date,
    );
  }
}

/// Writes [lines] into the making [making] of the Note [noteId], placed
/// after the key [after] in their order; with [first], the first of them
/// is never under a Line above.
void _writeLines(
  Store store,
  String noteId,
  String making,
  List<SentLine> lines, {
  required String after,
  bool first = false,
}) {
  var key = after;
  for (final (i, l) in lines.indexed) {
    key = LineOrder.after(key);
    writeLine(
      store,
      noteId,
      making,
      text: l.text,
      order: key,
      indent: l.indent && !(first && i == 0),
      checked: l.checked,
      received: l.id,
    );
  }
}

/// Applies the update [item] to the Note [noteId] as [changes] says, at
/// [now], in one go: back from the trash first when it is there, then
/// its text, its link, the Sections added, the Routines and Reminders
/// rescheduled, added and taken away, then its Checklist or Shopping
/// List.
void _apply(
  Store store,
  String noteId,
  SentItem item,
  SentItemChanges changes,
  DateTime now,
) {
  final at = now.toIso8601String();
  final routines = Routines(store);
  if (changes.restores) {
    store.append(noteId, NoteKeys.trashed, null);
    for (final id in store.entitiesOfType(RoutineKeys.typeRoutine)..sort()) {
      final routine = routines.byId(id);
      if (routine == null || routine.trashedWith != noteId) continue;
      store.append(id, RoutineKeys.trashed, null);
      store.append(id, RoutineKeys.trashedWith, null);
    }
  }
  if (changes.textBefore != null) {
    store.append(noteId, NoteKeys.text, _stored(item), date: now);
  }
  store.append(noteId, SentKeys.received, _link(item), date: now);
  for (final s in changes.sectionsAdded) {
    _writeSection(store, noteId, s);
  }
  for (final r in changes.rescheduled) {
    _writeSchedule(store, r.routine, r.after);
  }
  for (final r in changes.rerung) {
    _writeRering(store, r, now);
  }
  for (final r in changes.routinesAdded) {
    _writeRoutine(store, noteId, r, now);
  }
  for (final r in changes.routinesRemoved) {
    store.append(r.id, RoutineKeys.trashed, at);
  }
  if (changes.makesChecklist) {
    _writeChecklist(store, noteId, changes.linesAdded);
  } else if (changes.makesShoppingList) {
    _writeShoppingList(store, noteId, changes.linesAdded, now);
  } else if (_listHere(store, noteId) case final list?
      when changes.linesAdded.isNotEmpty) {
    var last = '';
    for (final l in list.lines) {
      if (l.order case final key?
          when LineOrder.isValid(key) && key.compareTo(last) > 0) {
        last = key;
      }
    }
    if (list.shopping) {
      _writeShoppingLines(
        store,
        noteId,
        list.making,
        changes.linesAdded,
        after: last,
        date: now,
      );
    } else {
      _writeLines(store, noteId, list.making, changes.linesAdded, after: last);
    }
  }
  for (final r in changes.linesRenamed) {
    final from = store.current(r.line, SentKeys.received);
    final text = StoredText.plain(r.after).encode();
    store.append(r.line, ChecklistKeys.text, text, date: now);
    store.append(r.line, SentKeys.received, from, date: now);
  }
  for (final l in changes.linesRemoved) {
    store.append(l.id, ChecklistKeys.trashed, at);
  }
  if (changes.makesPlain) store.append(noteId, ChecklistKeys.kind, null);
}

/// Moves the Note [noteId] to the trash for the cancellation [item], at
/// [now], with its Routines and Reminders: they come back with it. Those
/// of its own count even when the receiver merged it into another Note.
void _cancel(Store store, String noteId, SentItem item, DateTime now) {
  final at = now.toIso8601String();
  final routines = Routines(store);
  final ids = {
    for (final r in routines.ofNote(noteId)) r.id,
    for (final id in store.entitiesOfType(RoutineKeys.typeRoutine))
      if (routines.byId(id) case final r?
          when r.noteId == noteId && !r.isTrashed)
        id,
  }.toList()..sort();
  store.append(noteId, NoteKeys.trashed, at);
  for (final id in ids) {
    store.append(id, RoutineKeys.trashed, at);
    store.append(id, RoutineKeys.trashedWith, noteId);
  }
  store.append(noteId, SentKeys.received, _link(item), date: now);
}

/// A Section of the Note [noteId] holding [section].
void _writeSection(Store store, String noteId, SentSection section) {
  final id = 'section:${Store.newId()}';
  store.append(id, SectionKeys.type, SectionKeys.typeSection);
  store.append(id, SectionKeys.note, noteId);
  store.append(
    id,
    SectionKeys.captured,
    section.captured.toUtc().toIso8601String(),
  );
  store.append(
    id,
    SectionKeys.text,
    StoredText.of(section.format, section.text, section.version).encode(),
  );
}

/// The Note text of [item] as it is stored: in the format it came in, so
/// a text in a format this version does not know arrives whole.
String _stored(SentItem item) =>
    StoredText.of(item.textFormat, item.text, item.textVersion).encode();

/// A Routine or Reminder of the Note [noteId] as [routine] is, with its
/// Ring, knowing the sender's id for it; written, not spawned. Its Ring
/// and the link are written at [now], so an update knows what was sent
/// (obf-1259).
void _writeRoutine(
  Store store,
  String noteId,
  SentRoutine routine,
  DateTime now,
) {
  final id = 'routine:${Store.newId()}';
  final schedule = routine.schedule;
  store.append(id, RoutineKeys.type, RoutineKeys.typeRoutine);
  store.append(id, RoutineKeys.note, noteId);
  store.append(id, RoutineKeys.start, schedule.start.toString());
  store.append(id, RoutineKeys.times, schedule.times.join(','));
  if (schedule.rule case final rule?) {
    store.append(id, RoutineKeys.rule, rule.format());
  }
  if (routine.ring case final ring?) {
    writeRingCopy(store, id, ring, date: now);
  }
  store.append(id, SentKeys.received, routine.id, date: now);
}

/// Gives the Routine of [rering] the parts of the Ring it changes, at
/// [now], with its link again, so they count as sent (obf-1259): a sound
/// of one's own with its bytes and field, and every other sound of one's
/// own it held let go, as [Routines.setOwnSound] does.
void _writeRering(Store store, SentRering rering, DateTime now) {
  final id = rering.routine;
  for (final MapEntry(key: field, :value) in rering.parts.entries) {
    if (field != RoutineKeys.sound) {
      store.append(id, field, value, date: now);
      continue;
    }
    final own = rering.ring.own;
    final hash = ownSoundOf(value);
    if (own != null && hash == own.hash) {
      if (rering.ring.bytes case final bytes?) store.putSound(bytes);
      store.append(id, RoutineKeys.soundFile(own.hash), own.value, date: now);
    }
    store.append(id, field, value, date: now);
    letGoOwnSounds(store, id, keep: hash, date: now);
  }
  store.append(id, SentKeys.received, rering.from, date: now);
}

/// Gives the Routine [id] [schedule], writing only what changes, so what
/// was Done stays Done (as [Routines.reschedule], inside a batch).
void _writeSchedule(Store store, String id, Schedule schedule) {
  final current = store.currentFields(id);
  void write(String field, String? value) {
    if (current.containsKey(field) && current[field] == value) return;
    store.append(id, field, value);
  }

  write(RoutineKeys.start, schedule.start.toString());
  write(RoutineKeys.times, schedule.times.join(','));
  write(RoutineKeys.rule, schedule.rule?.format());
}

/// What a signature over [payload] covers.
Uint8List _signedBytes(String payload) =>
    utf8.encode('${SentAs.signed}$payload');

/// The key the content key is sealed with for one recipient: HKDF over
/// the X25519 secret, bound to both public keys.
Uint8List _wrapKey(List<int> shared, List<int> ephemeral, List<int> to) =>
    hkdfSha256(
      shared,
      salt: [...ephemeral, ...to],
      info: utf8.encode(SentAs.key),
    );

/// The signed file inside [sealed], opened with the first of [to] sealed
/// for this Device's X25519 key; null when none is.
Uint8List? _open(Store store, String sealed, List<Object?> to) {
  final Uint8List body;
  try {
    body = base64.decode(sealed);
  } on FormatException {
    throw const NotASentItem();
  }
  final secret = boxSecretOf(store.signingKey.seed);
  final mine = boxPublicOf(secret);
  for (final stanza in to) {
    if (stanza case {'eph': final String eph, 'key': final String wrapped}) {
      try {
        final public = base64.decode(eph);
        final shared = x25519(secret, public);
        if (shared == null) continue;
        final content = unseal(
          _wrapKey(shared, public, mine),
          base64.decode(wrapped),
          aad: SentAs.key,
        );
        if (content == null || content.length != areaKeyBytes) continue;
        return unseal(content, body, aad: SentAs.sealed);
      } on FormatException {
        continue;
      }
    }
  }
  return null;
}

Object? _json(List<int> bytes) {
  try {
    return jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const NotASentItem();
  }
}

/// The link [raw] on an accepted Note holds: the sender's key, the Sent
/// Item's id and the version accepted.
({String from, String id, int version})? _received(String? raw) {
  if (raw == null) return null;
  try {
    if (jsonDecode(raw) case {
      'from': final String from,
      'id': final String id,
      'version': final int version,
    }) {
      return (from: from, id: id, version: version);
    }
  } on FormatException {
    return null;
  }
  return null;
}
