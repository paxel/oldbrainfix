import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'account_notes.dart';
import 'area_keys.dart';
import 'boxes.dart';
import 'checklists.dart';
import 'entry.dart';
import 'extracted_text.dart';
import 'file_text.dart';
import 'hidden_from_ai.dart';
import 'logins.dart';
import 'markdown.dart';
import 'named_places.dart';
import 'note_kinds.dart';
import 'nudges.dart';
import 'person_notes.dart';
import 'places.dart';
import 'profiles.dart';
import 'routines.dart';
import 'schedule.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'shopping_lists.dart';
import 'store.dart';
import 'sync.dart';
import 'tallies.dart';
import 'text_boxes.dart';
import 'text_format.dart';

/// Field keys of a Note.
abstract final class NoteKeys {
  static const type = r'$type';
  static const typeNote = 'note';

  /// The Note's text with its format, as [StoredText.encode] writes it.
  static const text = 'text';
  static const captured = 'captured';

  /// Where the Note was captured, as [Coordinates.encode] writes it;
  /// absent while unknown.
  static const location = 'location';

  /// The Area or Topic the Note is filed in; absent while Unsorted.
  static const place = 'place';

  /// The Note's [Importance] by name; absent means normal.
  static const importance = 'importance';

  /// The language of its Code text (obf-1036): the scope of its grammar,
  /// `source.rust`; absent or empty when it has none.
  static const language = 'language';

  /// When the Note was moved to the trash; absent while it is not there.
  static const trashed = 'trashed';

  /// The Note this one was merged into; absent while it stands alone,
  /// null once its Merge was undone.
  static const merged = 'merged';

  /// When the Note first spawned a Routine or Reminder; absent before.
  /// Kept when its Routines are gone, so the Note stays out of Unsorted:
  /// spawning was a conscious decision (CONTEXT.md). Only sending the
  /// Notes of a deleted place back to Unsorted clears it.
  static const spawned = 'spawned';

  /// When the Note's Nudge is due, chosen at Capture; absent means
  /// [Notes.defaultNudge] after its capture.
  static const nudge = 'nudge';

  /// One field per photo, `photo:<hash>` = [photoAdded], so photos added
  /// on two Devices at once are both kept. The bytes are in the store's
  /// photos, under the hash ([Store.photo]). Null once the photo was
  /// removed (ADR 0020).
  static const photoPrefix = 'photo:';
  static const photoAdded = 'added';

  static String photo(String hash) => '$photoPrefix$hash';

  /// One field per voice recording, `audio:<hash>` = [audioAdded], as for
  /// photos. The bytes are in the store's audio, under the hash
  /// ([Store.audio]). Null once the recording was removed (ADR 0020).
  static const audioPrefix = 'audio:';
  static const audioAdded = 'added';

  static String audio(String hash) => '$audioPrefix$hash';

  /// The Transcript of a voice recording, `transcript:<hash>`, on the
  /// Note holding `audio:<hash>`. Null once it was read out into the
  /// Note's text (obf-1234, ADR 0025), or removed by a version before;
  /// absent means not transcribed (yet). A text is one versions before
  /// obf-1234 kept beside the recording, moved into the Note's text once
  /// ([Notes.moveExtractedTexts]); an empty one means no words were
  /// heard.
  static const transcriptPrefix = 'transcript:';

  static String transcript(String hash) => '$transcriptPrefix$hash';

  /// The Photo Text of a photo, `ocr:<hash>`, on the Note holding
  /// `photo:<hash>`, as for [transcriptPrefix].
  static const ocrPrefix = 'ocr:';

  static String ocr(String hash) => '$ocrPrefix$hash';

  /// One field per attached file (ADR 0047), `file:<hash>` = its name,
  /// media type and size as JSON ([Attachment.value]), so files attached
  /// on two Devices at once are both kept. The bytes are in the store's
  /// files, under the hash ([Store.file]). Null once the file was removed
  /// (ADR 0020).
  static const filePrefix = 'file:';

  static String file(String hash) => '$filePrefix$hash';

  /// The Attachment Text of an attached file, `fileText:<hash>`, on the
  /// Note holding `file:<hash>`, as for [transcriptPrefix].
  static const fileTextPrefix = 'fileText:';

  static String fileText(String hash) => '$fileTextPrefix$hash';

  /// The app something was shared in from, as [SourceApp.package] and
  /// [SourceApp.label]; absent for anything not shared in, or when the
  /// platform did not say.
  static const sourcePackage = 'sourcePackage';
  static const sourceLabel = 'sourceLabel';

  /// The titles of the calendar events running at Capture, as a JSON
  /// list; absent while unknown or off.
  static const calendar = 'calendar';

  /// The names of the Bluetooth devices connected at Capture, as a JSON
  /// list; absent while unknown or off.
  static const bluetooth = 'bluetooth';
}

/// Field keys of a Section.
abstract final class SectionKeys {
  static const type = r'$type';
  static const typeSection = 'section';

  /// The Note the Section belongs to.
  static const note = 'note';

  /// The Section's text with its format, as for [NoteKeys.text].
  static const text = 'text';
  static const captured = 'captured';

  /// Where the Section was captured, as for [NoteKeys.location].
  static const location = 'location';

  /// The calendar events and Bluetooth devices at its capture, as for
  /// [NoteKeys.calendar] and [NoteKeys.bluetooth].
  static const calendar = NoteKeys.calendar;
  static const bluetooth = NoteKeys.bluetooth;

  /// The language of its Code text, as for [NoteKeys.language]
  /// (obf-1236): each Section has its own.
  static const language = NoteKeys.language;

  /// When an Amend's Section was deleted (obf-1349), as for
  /// [NoteKeys.trashed]: it leaves its Note and waits in the trash for
  /// [Notes.trashKeep]. A merged Note's Section goes to the trash as the
  /// Note it is.
  static const trashed = NoteKeys.trashed;
}

/// An Amend's Section in the trash (obf-1349): the [section] as it read,
/// the Note it belongs to and when it was deleted.
class TrashedSection {
  final Section section;
  final Note note;
  final DateTime trashed;

  const TrashedSection({
    required this.section,
    required this.note,
    required this.trashed,
  });

  /// When it is purged.
  DateTime get purgeAt => trashed.add(Notes.trashKeep);
}

/// How much a Note matters (CONTEXT.md).
enum Importance { unimportant, normal, important }

/// What a Note without words is titled as where only its words fit, as
/// in a row or an alarm: a photo, a voice recording, or a file, which
/// goes by its name ([Note.wordlessName]); a list without a Name and
/// any of them by the list it is (#309), a Login, a Person, an Account,
/// a Tally and a Session by its kind (obf-1195, obf-1241, obf-1384,
/// obf-1389), and a Plain Note that holds nothing as one (obf-1395).
enum Wordless {
  photo,
  voiceRecording,
  file,
  checklist,
  shoppingList,
  login,
  person,
  account,
  tally,
  session,
  plain,
}

/// The list kinds a Note without words is titled by ([Note.wordless]).
const _titledLists = {
  ChecklistKeys.checklist,
  ShoppingKeys.shopping,
  LoginKeys.login,
  PersonKeys.person,
  AccountKeys.account,
};

/// The largest file that can be attached: the most a bundle, a Backup and
/// the local network carry of one (ADR 0003, 0047).
const maxFileBytes = 256 << 20;

/// The largest whole number a size or a page count is read as: what a
/// double holds exactly, so both cores read the same.
const _maxCount = 1 << 53;

/// The most characters of a file's name kept.
const _maxNameChars = 255;

/// The media type of a file no app named one for.
const unknownType = 'application/octet-stream';

/// A file attached to a Note (ADR 0047): its bytes are a blob, kept by its
/// hash; the rest is what the attaching Device wrote down. Another
/// person's Device may have written it, so it is read as data only: a
/// name without folders or control characters, a media type of the usual
/// shape, numbers that are whole.
class Attachment {
  final String hash;

  /// Its file name, without any folder; empty when none was given.
  final String name;

  /// Its media type in lower case, such as `application/pdf`;
  /// [unknownType] when none was given.
  final String mediaType;

  /// Its size in bytes.
  final int size;

  /// How many pages it has, when the attaching Device or one after it
  /// ([Notes.setAttachmentPages]) counted them.
  final int? pages;

  /// Whether only a computer reads its text (Q645,
  /// [FileTexts.computerReads]); until one has, a phone shows that the
  /// text follows from the computer.
  final bool computer;

  const Attachment({
    required this.hash,
    required this.name,
    required this.mediaType,
    required this.size,
    this.pages,
    this.computer = false,
  });

  /// What the file is, as far as its text goes.
  FileKind get kind => FileTexts.kindOf(name, mediaType);

  /// The attachment [hash] from the [value] of its field: whatever does
  /// not read is left empty, never an error.
  factory Attachment.read(String hash, String value) {
    Object? json;
    try {
      json = jsonDecode(value);
    } on FormatException {
      json = null;
    }
    final object = json is Map<String, Object?>
        ? json
        : const <String, Object?>{};
    int? count(String key) => switch (object[key]) {
      final int n when n >= 0 && n <= _maxCount => n,
      _ => null,
    };
    return Attachment(
      hash: hash,
      name: cleanName(switch (object['name']) {
        final String n => n,
        _ => '',
      }),
      mediaType: cleanType(switch (object['type']) {
        final String t => t,
        _ => '',
      }),
      size: count('size') ?? 0,
      pages: count('pages'),
      computer: object['computer'] == true,
    );
  }

  /// The value of its field: JSON, keys sorted, `computer` only when true
  /// and `pages` only when counted.
  String get value => jsonEncode({
    if (computer) 'computer': true,
    'name': name,
    'pages': ?pages,
    'size': size,
    'type': mediaType,
  });

  @override
  bool operator ==(Object other) =>
      other is Attachment &&
      other.hash == hash &&
      other.name == name &&
      other.mediaType == mediaType &&
      other.size == size &&
      other.pages == pages &&
      other.computer == computer;

  @override
  int get hashCode => Object.hash(hash, name, mediaType, size, pages, computer);

  @override
  String toString() => 'Attachment($name, $mediaType, $size, $hash)';
}

/// A file to attach: its [name], the media type the app was told (empty,
/// or `application/octet-stream`, for the one its name's ending says,
/// [FileTexts.mediaTypeOf]), its [bytes] and, for a PDF, how many [pages]
/// it has when the app counted them. A file kept already ([NewFile.kept])
/// comes by its [hash] and [size] instead of its bytes.
class NewFile {
  final String name;
  final String mediaType;
  final Uint8List bytes;
  final int? pages;

  /// The SHA-256 its bytes are kept under already, by [Blobs.putFrom] into
  /// the store's files; null while they are in [bytes].
  final String? hash;

  /// Its size in bytes.
  final int size;

  NewFile({
    required this.name,
    required this.bytes,
    this.mediaType = '',
    this.pages,
  }) : hash = null,
       size = bytes.length;

  /// A file whose bytes were kept already under [hash], [size] bytes
  /// long, off the UI isolate: attaching it only names it in the log.
  NewFile.kept({
    required this.name,
    required String this.hash,
    required this.size,
    this.mediaType = '',
    this.pages,
  }) : bytes = Uint8List(0);
}

/// [name] as a file's name is kept: the part after its last `/` or `\`,
/// without control characters and the marks that turn the direction of
/// text (which could make `exe.pdf` of `fdp.exe`), its blanks at the ends
/// trimmed, at most 255 characters; `.` and `..` are no name.
String cleanName(String name) {
  final base = name.substring(
    [
          name.lastIndexOf('/'),
          name.lastIndexOf(r'\'),
        ].reduce((a, b) => a > b ? a : b) +
        1,
  );
  final kept = String.fromCharCodes([
    for (final c in base.runes)
      if (!(c < 0x20 ||
          (c >= 0x7f && c <= 0x9f) ||
          (c >= 0x202a && c <= 0x202e) ||
          (c >= 0x2066 && c <= 0x2069) ||
          c == 0x200e ||
          c == 0x200f))
        c,
  ]);
  final trimmed = String.fromCharCodes(kept.trim().runes.take(_maxNameChars))
      .trim();
  return trimmed == '.' || trimmed == '..' ? '' : trimmed;
}

/// [mediaType] as a file's media type is kept: in lower case, without its
/// parameters, when it has the shape `type/subtype` of letters, digits and
/// `!#$&^_.+-`, at most 127 characters; [unknownType] otherwise.
String cleanType(String mediaType) {
  final bare = mediaType.split(';').first.trim();
  final lower = String.fromCharCodes([
    for (final c in bare.codeUnits) c >= 0x41 && c <= 0x5a ? c + 0x20 : c,
  ]);
  bool part(String p) =>
      p.isNotEmpty &&
      p.codeUnits.every(
        (c) =>
            (c >= 0x61 && c <= 0x7a) ||
            (c >= 0x30 && c <= 0x39) ||
            '!#\$&^_.+-'.codeUnits.contains(c),
      );
  final slash = lower.indexOf('/');
  if (slash < 0 || lower.length > 127) return unknownType;
  final (top, sub) = (lower.substring(0, slash), lower.substring(slash + 1));
  return part(top) && part(sub) ? lower : unknownType;
}

/// The app something was shared in from (CONTEXT.md, Capture Context).
class SourceApp {
  /// Its Android package, such as `com.whatsapp`.
  final String package;

  /// Its name as the Device showed it at capture time, or null when the
  /// Device could not tell.
  final String? label;

  const SourceApp(this.package, {this.label});

  /// What to show: the label, else the package.
  String get name {
    final label = this.label?.trim() ?? '';
    return label.isEmpty ? package : label;
  }

  @override
  bool operator ==(Object other) =>
      other is SourceApp && other.package == package && other.label == label;

  @override
  int get hashCode => Object.hash(package, label);
}

/// A calendar event the platform found running at capture time.
typedef RunningEvent = ({String title, bool allDay});

/// The titles of [events] worth keeping: the timed ones, or the all-day
/// ones when nothing else runs, as a birthday says little about the
/// moment. Blank and repeated titles are dropped.
List<String> runningEventTitles(Iterable<RunningEvent> events) {
  List<String> titles(bool allDay) => {
    for (final event in events)
      if (event.allDay == allDay && event.title.trim().isNotEmpty)
        event.title.trim(),
  }.toList();
  final timed = titles(false);
  return timed.isNotEmpty ? timed : titles(true);
}

/// What was true when a Note or Section was captured (CONTEXT.md): the
/// time, where it was, the app it was shared in from, the calendar
/// events running and the Bluetooth devices connected. All of it stays
/// in the Note, on the user's Devices.
class CaptureContext {
  final DateTime captured;

  /// Where it was captured, or null when that is unknown: denied,
  /// unavailable, or not arrived yet.
  final Coordinates? location;

  /// The Named Place [location] lies in, resolved when read, so a
  /// renamed, deleted or new Named Place shows on Notes captured before.
  final NamedPlace? namedPlace;

  /// The app it was shared in from, or null when it was not shared in or
  /// the platform did not say.
  final SourceApp? sourceApp;

  /// The titles of the calendar events running at capture; empty when
  /// none, unknown or off.
  final List<String> calendarEvents;

  /// The names of the Bluetooth devices connected at capture; empty when
  /// none, unknown or off.
  final List<String> bluetoothDevices;

  const CaptureContext({
    required this.captured,
    this.location,
    this.namedPlace,
    this.sourceApp,
    this.calendarEvents = const [],
    this.bluetoothDevices = const [],
  });

  /// Whether there is more than the time and place a card shows (UI
  /// laws, "Cards").
  bool get hasMore =>
      sourceApp != null ||
      calendarEvents.isNotEmpty ||
      bluetoothDevices.isNotEmpty;

  /// Whether [detail] shows in it.
  bool holds(CapturedDetail detail) => switch (detail) {
    CapturedDetail.place => location != null,
    CapturedDetail.event => calendarEvents.isNotEmpty,
    CapturedDetail.device => bluetoothDevices.isNotEmpty,
    CapturedDetail.app => sourceApp != null,
  };
}

/// A detail of a Capture Context the user can remove on its own (ADR
/// 0037): where it was captured (the coordinates, and with them the
/// Named Place), the calendar events running, the Bluetooth devices
/// connected and the app it was shared in from. The capture time is none:
/// it stays.
enum CapturedDetail { place, event, device, app }

/// A Note as the screens want it (CONTEXT.md).
class Note {
  /// Entity id, `note:<id>`.
  final String id;

  /// The text, the source text when its format is not known here.
  final String text;

  /// The format [text] is in ([TextFormats]).
  final String textFormat;

  /// The version of the structure [text] is stored in ([StoredText]).
  final int textVersion;

  /// Whether this version may change [text]: never one in a format it
  /// does not know, which it shows as its source text (ADR 0018).
  final bool textEditable;

  /// The language its text is coloured by while it is a Code text, the
  /// scope of a grammar (`source.rust`, obf-1036), or null for none.
  final String? codeLanguage;
  final CaptureContext context;

  /// The Area or Topic the Note is filed in, or null when it has none.
  final String? place;
  final Importance importance;

  /// When the Note was moved to the trash, or null when it is not there.
  final DateTime? trashed;

  /// The Note this one was merged into and now is a Section of, or null
  /// when it stands alone.
  final String? mergedInto;

  /// Whether the Note ever spawned a Routine or Reminder.
  final bool spawned;

  /// When its Nudge was asked for at Capture, or null when it was not.
  final DateTime? nudge;

  /// The hashes of its photos, in the order they were added.
  final List<String> photos;

  /// The hashes of its voice recordings, in the order they were added.
  final List<String> recordings;

  /// The Transcripts of its voice recordings still beside them, by
  /// recording hash: only those versions before obf-1234 kept there and
  /// not moved into its text yet ([Notes.moveExtractedTexts]).
  final Map<String, String> transcripts;

  /// The Photo Texts of its photos still beside them, as for
  /// [transcripts].
  final Map<String, String> photoTexts;

  /// The hashes of its photos that were removed while their Photo Text
  /// stays, in the order they were added; the text is in [photoTexts].
  /// Only versions before obf-1084 removed one so.
  final List<String> removedPhotos;

  /// The hashes of its voice recordings that were removed while their
  /// Transcript stays (obf-1207), in the order they were added; the text
  /// is in [transcripts].
  final List<String> removedRecordings;

  /// The hashes of its voice recordings whose Transcript was read out
  /// into its text (obf-1234), or removed by a version before, while the
  /// recording stays, in the order they were added; they are not
  /// transcribed again unless asked to (ADR 0025).
  final List<String> removedTranscripts;

  /// The hashes of its photos whose Photo Text was read out while the
  /// photo stays, as for [removedTranscripts].
  final List<String> removedPhotoTexts;

  /// The files attached to it (ADR 0047), in the order they were
  /// attached.
  final List<Attachment> attachments;

  /// The Attachment Texts of its files still beside them, as for
  /// [transcripts].
  final Map<String, String> attachmentTexts;

  /// Its files that were removed while their Attachment Text stays, in
  /// the order they were attached, as they were before; the text is in
  /// [attachmentTexts].
  final List<Attachment> removedAttachments;

  /// The hashes of its files whose Attachment Text was read out while the
  /// file stays, as for [removedPhotoTexts].
  final List<String> removedAttachmentTexts;

  /// The boxes of [text] as they show now, in the order they come
  /// (ADR 0035); none in a text this version may not change.
  final List<ShownBox> boxes;

  /// The list its `kind` names ([parseListKind]), [ChecklistKeys.checklist]
  /// or [ShoppingKeys.shopping] and any other an app may write, or null:
  /// what a list without a Name is titled as ([wordless], #309).
  final String? listKind;

  /// The username and the addresses of a Login (obf-1195, ADR 0064),
  /// which search reads beside its text; never its password or one-time
  /// code. Empty for any other Note.
  final List<String> loginTexts;

  /// The names, company, email addresses and phone numbers of a Person
  /// (obf-1241, ADR 0075), which search reads beside its text. Empty for
  /// any other Note.
  final List<String> personTexts;

  /// The IBAN of an Account, compact and in groups of four (obf-1363, ADR
  /// 0092), and the last four digits of its card's number (obf-1379, ADR
  /// 0093), which search reads beside its text. Empty for any other Note.
  final List<String> accountTexts;

  /// Whether it is titled a Tally while it has no words ([wordless],
  /// obf-1389): a field of a Tally lies on it ([Tallies.holdsAField]), or,
  /// for a Note without media or a list kind that shows no words, decided
  /// exactly for every text (obf-1395), on a Note merged into it, as
  /// [NoteKinds.of] reads a Tally. Only such a Note is looked up: the set
  /// the lookup asks is kept until the log changes, but worked out again
  /// for each Note asked while another thread writes, so a Note with
  /// words never asks it. For one with words it means nothing.
  final bool wordlessTally;

  /// Whether it is titled a Session while it has no words ([wordless],
  /// obf-1389): it holds the pool of a Session ([SessionKeys.pool]), or,
  /// for a Note as [wordlessTally] looks up, an older version left its
  /// setup on a Routine of it, as [NoteKinds.of] reads a Session: asked
  /// only of a Note that a Routine holding a pool names, a set kept as
  /// [wordlessTally]'s (obf-1395). As [wordlessTally], it means nothing
  /// for a Note with words.
  final bool wordlessSession;

  const Note({
    required this.id,
    required this.text,
    required this.context,
    this.textFormat = TextFormats.plain,
    this.textVersion = TextFormats.version,
    this.textEditable = true,
    this.codeLanguage,
    this.place,
    this.importance = Importance.normal,
    this.trashed,
    this.mergedInto,
    this.spawned = false,
    this.nudge,
    this.photos = const [],
    this.recordings = const [],
    this.transcripts = const {},
    this.photoTexts = const {},
    this.removedPhotos = const [],
    this.removedRecordings = const [],
    this.removedTranscripts = const [],
    this.removedPhotoTexts = const [],
    this.attachments = const [],
    this.attachmentTexts = const {},
    this.removedAttachments = const [],
    this.removedAttachmentTexts = const [],
    this.boxes = const [],
    this.listKind,
    this.loginTexts = const [],
    this.personTexts = const [],
    this.accountTexts = const [],
    this.wordlessTally = false,
    this.wordlessSession = false,
  });

  /// When the Note was captured.
  DateTime get captured => context.captured;

  /// [text] as it shows: each box in the glyph of its current state,
  /// without its id; what [boxes] count their offsets in, and what is
  /// copied, shared and saved (ADR 0035). [text] as it is in a format
  /// not known here.
  String get shownText => _shownText(text, textEditable, boxes);

  /// [shownText] as it reads without its marks, for search and previews.
  String get visibleText => TextFormats.visible(textFormat, shownText);

  /// [visibleText] as it reads on the screen where no tap uncovers it,
  /// each covered text as [Markdown.coveredMask] ([TextFormats.screen],
  /// obf-1190).
  String get screenText => TextFormats.screen(textFormat, shownText);

  /// Its photos shown beside its text (obf-1183, ADR 0060): those its
  /// formatted text does not place as images, in the order they were
  /// added; every one beside a text of another format.
  List<String> get photosBeside =>
      MarkdownImages.beside(textFormat, text, photos);

  bool get isTrashed => trashed != null;

  bool get isMerged => mergedInto != null;

  /// Not yet filed into an Area or Topic, not merged, not deleted and
  /// without a Routine or Reminder spawned from it (CONTEXT.md).
  bool get isUnsorted => place == null && !isTrashed && !isMerged && !spawned;

  /// When the Note's Nudge is due while it is Unsorted: the time chosen
  /// at Capture, else [Notes.defaultNudge] after it was captured.
  DateTime get nudgeAt => nudge ?? captured.add(Notes.defaultNudge);

  /// The file a Note made from a file alone shows as its card (ADR 0047):
  /// its one attached file, while its text is blank and it has no photo,
  /// recording or other file, removed ones included.
  Attachment? get aloneFile =>
      attachments.length == 1 &&
          shownText.trim().isEmpty &&
          photos.isEmpty &&
          removedPhotos.isEmpty &&
          recordings.isEmpty &&
          removedRecordings.isEmpty &&
          removedAttachments.isEmpty
      ? attachments.first
      : null;

  /// What the Note is titled as while its text is blank, removed photos,
  /// recordings and files whose texts stay included: a photo when it has
  /// one; else a voice recording when it has one; else a file when it has
  /// one, by [wordlessName]; else a Tally or a Session by its kind, as
  /// [NoteKinds.of] orders them (obf-1389); else a Checklist or a Shopping
  /// List by the list it is (#309), a Login, a Person or an Account by its
  /// kind, as its card names it (obf-1384); a Plain Note otherwise, one
  /// that holds nothing (obf-1395). Only meaningful while [shownName] is
  /// empty, as nothing titles a Note with words by it; then it is right
  /// for every text, as a legacy Session or a Note a Tally was merged
  /// into is looked up for every text that shows no words: blank, marks
  /// alone, an empty code block, a link without a label, an Extracted
  /// text header with nothing under it ([certainlyShowsWords]).
  Wordless get wordless {
    if (photos.isNotEmpty || removedPhotos.isNotEmpty) return Wordless.photo;
    if (recordings.isNotEmpty || removedRecordings.isNotEmpty) {
      return Wordless.voiceRecording;
    }
    if (attachments.isNotEmpty || removedAttachments.isNotEmpty) {
      return Wordless.file;
    }
    if (wordlessTally) return Wordless.tally;
    if (wordlessSession) return Wordless.session;
    return switch (listKind) {
      ChecklistKeys.checklist => Wordless.checklist,
      ShoppingKeys.shopping => Wordless.shoppingList,
      LoginKeys.login => Wordless.login,
      PersonKeys.person => Wordless.person,
      AccountKeys.account => Wordless.account,
      _ => Wordless.plain,
    };
  }

  /// The name a Note titled [Wordless.file] goes by (#267): its first
  /// attached file's, else its first removed one's; empty when that file
  /// has no name, or for any other Note.
  String get wordlessName => wordless == Wordless.file
      ? (attachments.firstOrNull ?? removedAttachments.first).name
      : '';

  /// The name the Note is shown by where only its words fit: on cards,
  /// the Agenda, in the calendar and in notifications (obf-1049). Its text
  /// as it reads on the screen ([screenText], its covered text as
  /// [Markdown.coveredMask], obf-1190), text read out of its files
  /// included (obf-1234), from the first line with words after the
  /// header of a block it starts with ([ExtractedText.unheaded]); empty
  /// when it has none, and then it is titled by [wordless].
  String get shownName => _nameShown(textFormat, shownText);

  /// What a calendar entry of the Note reads, its first line the entry's
  /// title and the whole its description: its text as it reads on the
  /// screen ([screenText], obf-1190), as a calendar shows it where no tap
  /// uncovers it, from the first line with words after the header of a
  /// block it starts with, as [shownName]; empty when it has none.
  String get calendarText => shownName;
}

/// A dated part of a Note, added by Amend or Merge (CONTEXT.md).
class Section {
  /// Entity id: `section:<id>` for an Amend, the merged Note's
  /// `note:<id>` for a Merge.
  final String id;
  final String noteId;

  /// The text, the source text when its format is not known here.
  final String text;

  /// The format [text] is in, the version of its structure and whether
  /// this version may change it, as for [Note.textFormat],
  /// [Note.textVersion] and [Note.textEditable].
  final String textFormat;
  final int textVersion;
  final bool textEditable;
  final CaptureContext context;

  /// The hashes of its photos: a merged Note's photos travel with it.
  final List<String> photos;

  /// The hashes of its voice recordings: a merged Note's recordings
  /// travel with it.
  final List<String> recordings;

  /// The Transcripts of [recordings], by recording hash, as for
  /// [Note.transcripts].
  final Map<String, String> transcripts;

  /// The Photo Texts of [photos], by photo hash, as for
  /// [Note.photoTexts].
  final Map<String, String> photoTexts;

  /// The photos and voice recordings removed while their texts stay, as
  /// for [Note.removedPhotos] and [Note.removedRecordings].
  final List<String> removedPhotos;
  final List<String> removedRecordings;

  /// The recordings and photos whose texts were removed while they stay,
  /// as for [Note.removedTranscripts] and [Note.removedPhotoTexts].
  final List<String> removedTranscripts;
  final List<String> removedPhotoTexts;

  /// A merged Note's attached files with their Attachment Texts, those
  /// removed and those whose texts were removed, as for
  /// [Note.attachments]; an Amend has none.
  final List<Attachment> attachments;
  final Map<String, String> attachmentTexts;
  final List<Attachment> removedAttachments;
  final List<String> removedAttachmentTexts;

  /// The boxes of [text] as they show now, as for [Note.boxes].
  final List<ShownBox> boxes;

  /// The language its Code text is coloured by, as for
  /// [Note.codeLanguage]: its own (obf-1236), a merged Note's that of the
  /// Note.
  final String? codeLanguage;

  /// When [text] was last edited (#183): the date of the text that shows,
  /// once more than the text it was captured with is kept; null while it
  /// was never edited. Whatever date it shows, [created] stays.
  final DateTime? modified;

  /// Who edited [text] last, as their Profile shows ([People.editorOf]):
  /// the user's own Profile for an edit on one of their Devices; null
  /// while it was never edited ([modified] is null) and for a writer not
  /// known.
  final Profile? editedBy;

  const Section({
    required this.id,
    required this.noteId,
    required this.text,
    required this.context,
    this.modified,
    this.editedBy,
    this.textFormat = TextFormats.plain,
    this.textVersion = TextFormats.version,
    this.textEditable = true,
    this.photos = const [],
    this.recordings = const [],
    this.transcripts = const {},
    this.photoTexts = const {},
    this.removedPhotos = const [],
    this.removedRecordings = const [],
    this.removedTranscripts = const [],
    this.removedPhotoTexts = const [],
    this.attachments = const [],
    this.attachmentTexts = const {},
    this.removedAttachments = const [],
    this.removedAttachmentTexts = const [],
    this.boxes = const [],
    this.codeLanguage,
  });

  /// When the Section was captured, by Amend or as the merged Note; an
  /// edit of its text leaves it as it is.
  DateTime get created => context.captured;

  /// [text] as it shows, as for [Note.shownText].
  String get shownText => _shownText(text, textEditable, boxes);

  /// [shownText] as it reads without its marks, as for
  /// [Note.visibleText].
  String get visibleText => TextFormats.visible(textFormat, shownText);

  /// Its photos shown beside its text, as for [Note.photosBeside].
  List<String> get photosBeside =>
      MarkdownImages.beside(textFormat, text, photos);
}

/// The name a Note's [shownText] in [format] is shown by
/// ([Note.shownName]); empty when it shows no words.
String _nameShown(String format, String shownText) {
  final screen = TextFormats.screen(format, ExtractedText.unheaded(shownText));
  return screen.trim().isEmpty ? '' : screen;
}

/// Whether the Note whose stored text is [text] in [format] certainly
/// shows words as its name ([Note.shownName]), told from the text alone
/// by looking for a few marks and a letter in it (obf-1395). Never yes
/// for a text whose name is empty; no for some that show words, whose
/// name [Notes] then works out.
///
/// What can hide every word of a text: an Extracted text header
/// ([ExtractedText.unheaded], `8<` in its scissors line), in any format;
/// in a formatted one also a link's or an image's destination (`](`),
/// the names of a bracketed or a doodle's span (`]{`) and of a
/// highlight's colour (`=={`), a code fence's info string (three
/// backticks or tildes), a table's delimiter row, the line marking its
/// first column and its cells beyond its header's (`|`, which every
/// delimiter row holds) and a numbered item's number. A text of any other format shows all it holds but a
/// box's id, whose glyph stays; a formatted one without those marks
/// shows every letter, and every character beyond ASCII that is no
/// space Dart's `trim` takes off. As the desktop core's
/// `certainly_shows_words`.
@visibleForTesting
bool certainlyShowsWords(String format, String text) {
  if (text.contains('8<')) return false;
  if (format != TextFormats.markdown) return text.trim().isNotEmpty;
  for (final mark in _hidingMarks) {
    if (text.contains(mark)) return false;
  }
  for (final c in text.runes) {
    if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) return true;
    if (c > 0x7F && !_trimmed(c)) return true;
  }
  return false;
}

/// Whether a Note whose stored text is [text], with [boxes], shows words
/// as its name ([Note.shownName]), decided exactly: none when it is
/// blank, else by the text alone where that tells
/// ([certainlyShowsWords]), else by working the name out (obf-1395).
bool _showsWords(StoredText text, List<ShownBox> boxes) {
  if (text.text.trim().isEmpty) return false;
  if (certainlyShowsWords(text.format, text.text)) return true;
  final shown = _shownText(text.text, text.editable, boxes);
  return _nameShown(text.format, shown).isNotEmpty;
}

/// The marks without which nothing of a formatted text hides its
/// letters ([certainlyShowsWords]).
const _hidingMarks = ['](', ']{', '=={', '```', '~~~', '|'];

/// Whether Dart's `trim` takes [c], beyond ASCII, off a text's ends: a
/// space of Unicode's White_Space or the byte order mark.
bool _trimmed(int c) =>
    c == 0x85 ||
    c == 0xA0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000 ||
    c == 0xFEFF;

/// [text] with each of [boxes] in the glyph of its state and no ids,
/// when [editable]; else as it is.
String _shownText(String text, bool editable, List<ShownBox> boxes) {
  if (!editable) return text;
  if (boxes.isEmpty) return TextBoxes.strip(text);
  return TextBoxes.shown(text, {for (final b in boxes) b.id: ?b.last}).text;
}

/// How a diary of cards is ordered.
enum DiaryOrder {
  /// Newest capture first.
  time,

  /// Important first, unimportant last; newest capture first within each.
  importance,
}

/// [notes] as a diary in [order], without the unimportant ones when
/// [hideUnimportant] is set.
List<Note> diary(
  Iterable<Note> notes, {
  DiaryOrder order = DiaryOrder.time,
  bool hideUnimportant = false,
}) {
  final shown = [
    for (final note in notes)
      if (!hideUnimportant || note.importance != Importance.unimportant) note,
  ];
  shown.sort((a, b) {
    if (order == DiaryOrder.importance) {
      final byImportance = b.importance.index.compareTo(a.importance.index);
      if (byImportance != 0) return byImportance;
    }
    return b.captured.compareTo(a.captured);
  });
  return shown;
}

/// Capturing, changing and reading Notes.
class Notes {
  /// How long a deleted Note stays in the trash before it is purged.
  static const trashKeep = Duration(days: 30);

  /// How long after Capture the Nudge comes when none was picked (UI
  /// laws, "Capture").
  static const defaultNudge = Duration(hours: 1);

  final Store store;

  Notes(this.store);

  /// Captures a new Note at the store's now with [text], [photos] and
  /// voice [recordings], filed into the Area or Topic [place] when one is
  /// given, nudged [nudgeIn] from now while it is Unsorted. The text may
  /// be empty for a photo or voice Note, and for a Note made from a file
  /// alone, which shows the file as its card ([Note.aloneFile]); it is in
  /// [format]. The photos are kept without their metadata, the attached
  /// [files] as they are (ADR 0047); one larger than [maxFileBytes] is
  /// refused and nothing is written. A Note shared in from another app
  /// records it as [sourceApp].
  Note capture(
    String text, {
    String format = TextFormats.plain,
    String? place,
    Duration? nudgeIn,
    List<Uint8List> photos = const [],
    List<Uint8List> recordings = const [],
    List<NewFile> files = const [],
    SourceApp? sourceApp,
  }) {
    _requireFormat(format);
    files.forEach(_requireSize);
    if (place != null && !Places(store).isPlace(place)) {
      throw ArgumentError.value(place, 'place', 'not an Area or Topic');
    }
    if (place != null && !store.mayWriteIn(place)) {
      throw StateError('no role in the Shared Area of $place');
    }
    final id = 'note:${Store.newId()}';
    final now = store.clock().toUtc();
    // The bytes are kept before the log names them.
    final hashes = [for (final bytes in photos) store.putPhoto(bytes)];
    final audio = [for (final bytes in recordings) store.putAudio(bytes)];
    final attached = [for (final file in files) _keepFile(file)];
    store.batch(() {
      store.append(id, NoteKeys.type, NoteKeys.typeNote, date: now);
      store.append(id, NoteKeys.captured, now.toIso8601String(), date: now);
      store.append(
        id,
        NoteKeys.text,
        StoredText.of(format, _boxed(text, format)).encode(),
        date: now,
      );
      if (place != null) store.append(id, NoteKeys.place, place, date: now);
      if (nudgeIn != null) {
        final due = now.add(nudgeIn).toIso8601String();
        store.append(id, NoteKeys.nudge, due, date: now);
      }
      for (final hash in hashes) {
        store.append(id, NoteKeys.photo(hash), NoteKeys.photoAdded, date: now);
      }
      for (final hash in audio) {
        store.append(id, NoteKeys.audio(hash), NoteKeys.audioAdded, date: now);
      }
      for (final file in attached) {
        store.append(id, NoteKeys.file(file.hash), file.value, date: now);
      }
      if (sourceApp != null) {
        final app = sourceApp;
        store.append(id, NoteKeys.sourcePackage, app.package, date: now);
        if (app.label case final label?) {
          store.append(id, NoteKeys.sourceLabel, label, date: now);
        }
      }
    });
    return byId(id) ??
        (throw StateError('$id does not read back after it was written'));
  }

  /// Adds the photo [bytes] to the Note [noteId], without their metadata;
  /// returns the hash it is kept under.
  String addPhoto(String noteId, Uint8List bytes) {
    _requireNote(noteId);
    final hash = store.putPhoto(bytes);
    store.append(noteId, NoteKeys.photo(hash), NoteKeys.photoAdded);
    return hash;
  }

  /// The bytes of the photo [hash], or null when they are not on this
  /// Device (yet).
  Uint8List? photoBytes(String hash) => store.photo(hash);

  /// Adds the voice recording [bytes] to the Note [noteId]; returns the
  /// hash it is kept under.
  String addRecording(String noteId, Uint8List bytes) {
    _requireNote(noteId);
    final hash = store.putAudio(bytes);
    store.append(noteId, NoteKeys.audio(hash), NoteKeys.audioAdded);
    return hash;
  }

  /// The bytes of the voice recording [hash], or null when they are not
  /// on this Device (yet).
  Uint8List? recordingBytes(String hash) => store.audio(hash);

  /// Attaches [file] to the Note [noteId] (ADR 0047), its bytes kept as
  /// they are; returns the hash they are kept under. A file larger than
  /// [maxFileBytes] is refused. The same file attached again keeps one
  /// field, written anew.
  String attachFile(String noteId, NewFile file) {
    _requireNote(noteId);
    _requireSize(file);
    final attachment = _keepFile(file);
    store.append(noteId, NoteKeys.file(attachment.hash), attachment.value);
    return attachment.hash;
  }

  static void _requireSize(NewFile file) {
    if (file.size > maxFileBytes) {
      throw ArgumentError.value(
        file.name,
        'file',
        'larger than $maxFileBytes bytes',
      );
    }
  }

  /// Keeps the bytes of [file], unless they are kept already, and gives
  /// what its field holds. A file said to be kept whose bytes are not
  /// here is refused: the log never names a file that is not there.
  Attachment _keepFile(NewFile file) {
    final kept = file.hash;
    if (kept != null && !store.hasFile(kept)) {
      throw ArgumentError.value(file.name, 'file', 'its bytes are not kept');
    }
    final hash = kept ?? store.putFile(file.bytes);
    final name = cleanName(file.name);
    // A type not named is the one its name's ending says.
    final named = cleanType(file.mediaType);
    final mediaType = named == unknownType
        ? FileTexts.mediaTypeOf(name)
        : named;
    final size = file.size;
    final pages = switch (file.pages) {
      final int p when p >= 0 && p <= _maxCount => p,
      _ => null,
    };
    return Attachment(
      hash: hash,
      name: name,
      mediaType: mediaType,
      size: size,
      pages: pages,
      computer: FileTexts.computerReads(
        FileTexts.kindOf(name, mediaType),
        size,
        pages,
      ),
    );
  }

  /// The bytes of the attached file [hash], or null when they are not on
  /// this Device (yet).
  Uint8List? fileBytes(String hash) => store.file(hash);

  /// Puts [text], the Attachment Text read out of the file [hash] of the
  /// Note [noteId], a merged one included, tidied ([FileTexts.tidy]),
  /// into the Note's text as [_readOut] does; whether it did.
  /// A text read out of a file of a kind that gives Markdown
  /// ([FileKind.givesMarkdown]) goes in as formatted text
  /// ([ExtractedText.markdownBlock], obf-1235).
  bool setAttachmentText(String noteId, String hash, String text) {
    _requireAttached(noteId, hash);
    final markdown =
        byId(noteId)?.attachments
            .any((a) => a.hash == hash && a.kind.givesMarkdown) ??
        false;
    return _readOut(
      noteId,
      NoteKeys.fileText(hash),
      FileTexts.tidy(text),
      markdown: markdown,
    );
  }

  /// Puts [text], read out of a file of the Note [noteId], into its text
  /// at once (obf-1234): a block of its own after the text, under
  /// [ExtractedText.header] ([ExtractedText.block]), whatever its length;
  /// nothing when it has no words. Its [field], the file's text field,
  /// becomes null in the same batch: nothing stays beside the file, and
  /// the file counts as read, so no Device reads it again on its own.
  /// Read again, the file adds one more block. Whether it did: nothing is
  /// written, and the file stays unread for the owner's Device, while
  /// the Note is not this Device's to change ([SharedAreas.mayChange]) or
  /// its text is in a format not known here (ADR 0018). A [markdown]
  /// text goes in as formatted text ([ExtractedText.markdownBlock]).
  bool _readOut(
    String noteId,
    String field,
    String text, {
    bool markdown = false,
  }) {
    final note = byId(noteId);
    if (note == null || !_mayReadOutInto(note)) return false;
    store.batch(() {
      if (text.trim().isNotEmpty) {
        edit(
          noteId,
          ExtractedText.append(
            note.text,
            markdown
                ? ExtractedText.markdownBlock(note.textFormat, text)
                : ExtractedText.block(note.textFormat, text),
          ),
        );
      }
      store.append(noteId, field, null);
    });
    return true;
  }

  /// Whether text read out of a file may go into the text of [note]: it
  /// is in a format known here and the Note is this Device's to change.
  bool _mayReadOutInto(Note note) =>
      note.textEditable && store.mayChange(note.id);

  /// Moves every Transcript, Photo Text and Attachment Text still beside
  /// a file, of a removed file too, into its Note's text (obf-1234), each
  /// as [_readOut] puts one there, Note by Note in the order of their ids,
  /// the texts of one Note in the order their fields were first written,
  /// in one batch per Note; an empty one, of a reading that found
  /// nothing, stays as it is. Notes this Device may not change, or whose
  /// text is in a format not known here, are skipped: their owner's
  /// Device moves them. Run at each start, it moves only what came from
  /// versions before since. A voice capture still owing a Shopping List
  /// the items said ([ShoppingLists.owedTo]) gets them added first, as
  /// [ShoppingLists.addOwedLines] adds them. Returns how many Notes it
  /// changed.
  int moveExtractedTexts(WallClock wallClock) {
    const prefixes = [
      NoteKeys.transcriptPrefix,
      NoteKeys.ocrPrefix,
      NoteKeys.fileTextPrefix,
    ];
    final ids = {
      for (final prefix in prefixes)
        for (final (id, _) in store.fieldsWithPrefix(prefix)) id,
    }.toList()..sort();
    var moved = 0;
    for (final id in ids) {
      final fields = store.currentFields(id);
      if (fields[NoteKeys.type] != NoteKeys.typeNote) continue;
      final texts = [
        for (final MapEntry(:key, :value) in fields.entries)
          if (value != null &&
              value.trim().isNotEmpty &&
              prefixes.any(key.startsWith))
            (key, value),
      ];
      if (texts.isEmpty) continue;
      final note = byId(id);
      if (note == null || !_mayReadOutInto(note)) continue;
      store.batch(() {
        var text = note.text;
        for (final (_, value) in texts) {
          text = ExtractedText.append(
            text,
            ExtractedText.block(note.textFormat, value),
          );
        }
        edit(id, text);
        // Each before its field is null, so the owed Lines are settled
        // only with the last.
        final shopping = ShoppingLists(store);
        for (final (key, value) in texts) {
          store.append(id, key, null);
          if (key.startsWith(NoteKeys.transcriptPrefix)) {
            shopping.addOwedLines(id, value, wallClock);
          }
        }
      });
      moved++;
    }
    return moved;
  }

  /// The attached files whose text is still to be read, newest capture
  /// first: those of a kind with text ([FileKind.hasText]) not read yet,
  /// on every Note not in the trash, merged ones included, whose text may
  /// take it ([_readOut]). On a phone ([computer] false) those only a
  /// computer reads are left out (Q645).
  List<({String noteId, String hash})> unreadAttachments({
    required bool computer,
  }) {
    return _unreadFiles(
      (note, file) =>
          note.textEditable &&
          file.kind.hasText &&
          (computer || !file.computer),
    );
  }

  /// The attached PDFs still to be read whose pages nobody counted, as
  /// those of a Mail (obf-1400), in the order of [unreadAttachments]: on
  /// every Note not in the trash, merged ones included, that is this
  /// Device's to change. Each is left to a computer until
  /// [setAttachmentPages] writes its count down. One another person added
  /// is left to their Devices, as whoever writes its field next to them
  /// would be shown as the one who added it ([People.fileAddedBy]).
  List<({String noteId, String hash})> uncountedPdfs() => _unreadFiles(
    (note, file) =>
        file.kind == FileKind.pdf &&
        file.pages == null &&
        store.fileAddedBy(note.id, file.hash) == null,
  );

  /// Writes down that the attached PDF [hash] of the Note [noteId], a
  /// merged one included, has [pages] pages, and anew whether only a
  /// computer reads it ([FileTexts.computerReads]); its name, type and
  /// size stay (obf-1400). Whether it did: nothing is written for a file
  /// not there, no PDF or counted already, for a number no page count is
  /// read as, and on a Note that is not this Device's to change
  /// ([SharedAreas.mayChange]).
  bool setAttachmentPages(String noteId, String hash, int pages) {
    if (pages < 0 || pages > _maxCount) return false;
    final file = byId(noteId)?.attachments
        .where((a) => a.hash == hash)
        .firstOrNull;
    if (file == null ||
        file.kind != FileKind.pdf ||
        file.pages != null ||
        !store.mayChange(noteId)) {
      return false;
    }
    final counted = Attachment(
      hash: hash,
      name: file.name,
      mediaType: file.mediaType,
      size: file.size,
      pages: pages,
      computer: FileTexts.computerReads(file.kind, file.size, pages),
    );
    store.append(noteId, NoteKeys.file(hash), counted.value);
    return true;
  }

  /// The attached files not read yet that [wanted] takes, newest capture
  /// first, on every Note not in the trash, merged ones included, that is
  /// this Device's to change.
  List<({String noteId, String hash})> _unreadFiles(
    bool Function(Note note, Attachment file) wanted,
  ) {
    bool waits(Note note, Attachment file) =>
        wanted(note, file) &&
        !note.attachmentTexts.containsKey(file.hash) &&
        !note.removedAttachmentTexts.contains(file.hash);
    final waiting = [
      for (final note in _holding(NoteKeys.filePrefix))
        if (note.attachments.any((a) => waits(note, a))) note,
    ];
    final changeable = _changeable([for (final note in waiting) note.id]);
    final notes = [
      for (final note in waiting)
        if (changeable.contains(note.id)) note,
    ];
    // By id within one capture time, so both cores list them alike.
    notes.sort((a, b) {
      final byTime = b.captured.compareTo(a.captured);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return [
      for (final note in notes)
        for (final file in note.attachments)
          if (waits(note, file)) (noteId: note.id, hash: file.hash),
    ];
  }

  /// Whether this Device may remove the attached file [hash] of the Note
  /// [noteId], a merged one included: the file is there, and the Note is
  /// this Device's to change.
  bool mayRemoveAttachment(String noteId, String hash) {
    final note = byId(noteId);
    return note != null &&
        note.attachments.any((a) => a.hash == hash) &&
        store.mayChange(noteId);
  }

  /// Removes the attached file [hash] from the Note [noteId]; nothing
  /// else changes, its text read out stays in the Note's text (ADR 0020,
  /// obf-1234). Refused unless [mayRemoveAttachment].
  void removeAttachment(String noteId, String hash) {
    _requireAttached(noteId, hash);
    if (!mayRemoveAttachment(noteId, hash)) {
      throw StateError('the file $hash of $noteId may not be removed here');
    }
    store.append(noteId, NoteKeys.file(hash), null);
    store.dropRemovedBlobs();
  }

  /// Whether this Device may move the attached file [hash] of the Note
  /// [noteId], a merged one included, to the Note [intoId] (obf-1404):
  /// two Notes, the file there, the first Note and the one it is merged
  /// into not in the trash, the second in the lists, both this Device's to
  /// change ([SharedAreas.mayChange]), and Hidden from AI and a Shared
  /// Area not meeting, as for a Merge ([merge]). What the apps offer under
  /// Move to another Note….
  bool mayMoveAttachment(String noteId, String hash, String intoId) {
    if (!_mayPassAttachment(noteId, hash, intoId)) return false;
    try {
      refuseHiddenMerge([noteId], intoId);
    } on HiddenFromAiRefused {
      return false;
    }
    return true;
  }

  /// [mayMoveAttachment] but for Hidden from AI.
  bool _mayPassAttachment(String noteId, String hash, String intoId) {
    if (noteId == intoId || _leaving(noteId, hash) == null) return false;
    final into = byId(intoId);
    return into != null &&
        !into.isTrashed &&
        !into.isMerged &&
        store.mayChange(intoId);
  }

  /// Moves the attached file [hash] from the Note [noteId], a merged one
  /// included, to the Note [intoId] (obf-1404), in one batch: the second
  /// holds it, its name, type, size and pages as they read, before the
  /// first lets it go, so its bytes always have a Note. One that holds the
  /// file already keeps it as it is, and the first only lets it go.
  ///
  /// The text read out of the file stays in the first Note's text: nothing
  /// there says which file a block came from or where it ends (obf-1234).
  /// In the second the file waits to be read as one just attached, unless
  /// it was read there before. Refused unless [mayMoveAttachment], with
  /// [HiddenFromAiRefused] where Hidden from AI and a Shared Area would
  /// meet.
  void moveAttachment(String noteId, String hash, String intoId) {
    _requireAttached(noteId, hash);
    final file = _leaving(noteId, hash)?.file;
    if (file == null || !_mayPassAttachment(noteId, hash, intoId)) {
      throw StateError(
        'the file $hash of $noteId may not be moved to $intoId here',
      );
    }
    refuseHiddenMerge([noteId], intoId);
    final held = byId(intoId)?.attachments.any((a) => a.hash == hash) ?? false;
    store.batch(() {
      if (!held) store.append(intoId, NoteKeys.file(hash), file.value);
      store.append(noteId, NoteKeys.file(hash), null);
    });
  }

  /// Makes a Note of the attached file [hash] of the Note [noteId], a
  /// merged one included (obf-1404), and gives its id: a Plain Note
  /// captured now without a text, filed where the Note lies (the one it is
  /// merged into), Unsorted when that is, which takes the file as
  /// [moveAttachment] moves it, in the same batch. The file waits to be
  /// read, and its text becomes the Note's. It carries the Hidden from AI
  /// mark when the Note, or the one it is merged into, carries one of its
  /// own, as [splitToOwnNote]. Refused for a Note in the trash or merged
  /// into one, and unless [mayRemoveAttachment].
  String noteOfAttachment(String noteId, String hash) {
    _requireAttached(noteId, hash);
    final leaving = _leaving(noteId, hash);
    if (leaving == null) {
      throw StateError('the file $hash of $noteId may not leave it here');
    }
    final (:file, :shown) = leaving;
    final hidden = {noteId, shown.id}.any(store.isMarkedHiddenFromAi);
    return store.batch(() {
      final made = capture('', place: shown.place).id;
      store.append(made, NoteKeys.file(hash), file.value);
      if (hidden) {
        store.append(
          HiddenFromAiKeys.of(made),
          HiddenFromAiKeys.hidden,
          HiddenFromAiKeys.on,
        );
      }
      store.append(noteId, NoteKeys.file(hash), null);
      return made;
    });
  }

  /// The attached file [hash] of the Note [noteId] and the Note that shows
  /// it, the one [noteId] is merged into or itself; null when it is not
  /// there or may not leave: neither Note may be in the trash, and
  /// [noteId] is this Device's to change.
  ({Attachment file, Note shown})? _leaving(String noteId, String hash) {
    final note = byId(noteId);
    final file = note?.attachments.where((a) => a.hash == hash).firstOrNull;
    final shown = switch (note?.mergedInto) {
      final into? => byId(into),
      null => note,
    };
    if (note == null ||
        file == null ||
        shown == null ||
        note.isTrashed ||
        shown.isTrashed ||
        !store.mayChange(noteId)) {
      return null;
    }
    return (file: file, shown: shown);
  }

  void _requireAttached(String noteId, String hash) {
    if (byId(noteId)?.attachments.any((a) => a.hash == hash) != true) {
      throw ArgumentError.value(hash, 'hash', 'not a file of $noteId');
    }
  }

  /// Puts [text], the Transcript of the voice recording [hash] of the
  /// Note [noteId], a merged one included, into the Note's text as
  /// [_readOut] does; whether it did. The recording stays as it is.
  bool setTranscript(String noteId, String hash, String text) {
    if (byId(noteId)?.recordings.contains(hash) != true) {
      throw ArgumentError.value(hash, 'hash', 'not a recording of $noteId');
    }
    return _readOut(noteId, NoteKeys.transcript(hash), text);
  }

  /// The voice recordings not transcribed yet, newest capture first:
  /// those of every Note not in the trash, merged ones included, whose
  /// text may take their Transcript ([_readOut]).
  List<({String noteId, String hash})> untranscribed() => _waiting(
    NoteKeys.audioPrefix,
    NoteKeys.audioAdded,
    NoteKeys.transcriptPrefix,
  );

  /// Puts [text], the Photo Text of the photo [hash] of the Note
  /// [noteId], a merged one included, into the Note's text as [_readOut]
  /// does; whether it did. The photo stays as it is.
  bool setPhotoText(String noteId, String hash, String text) {
    if (byId(noteId)?.photos.contains(hash) != true) {
      throw ArgumentError.value(hash, 'hash', 'not a photo of $noteId');
    }
    return _readOut(noteId, NoteKeys.ocr(hash), text);
  }

  /// The photos not read yet, newest capture first, as for
  /// [untranscribed].
  List<({String noteId, String hash})> unreadPhotos() =>
      _waiting(NoteKeys.photoPrefix, NoteKeys.photoAdded, NoteKeys.ocrPrefix);

  /// The photos or recordings, fields under [prefix] holding [added],
  /// without a field under [textPrefix], newest capture first: those of
  /// every Note not in the trash, merged ones included, whose text may
  /// take their text ([_readOut]). Told from the fields of the Notes holding one, read in one
  /// query, without making a Note: made one by one, they held the phone
  /// up for each photo or recording read after an import (obf-1094).
  List<({String noteId, String hash})> _waiting(
    String prefix,
    String added,
    String textPrefix,
  ) {
    final holding = {for (final (id, _) in store.fieldsWithPrefix(prefix)) id};
    final ids = [
      for (final id in store.everOfType(NoteKeys.typeNote))
        if (holding.contains(id)) id,
    ];
    final read = store.currentFieldsOf(ids);
    final notes = <({String id, DateTime captured, List<String> hashes})>[];
    for (final id in ids) {
      final fields = read[id];
      if (fields == null ||
          fields[NoteKeys.type] != NoteKeys.typeNote ||
          fields[NoteKeys.trashed] != null) {
        continue;
      }
      final captured = fields[NoteKeys.captured];
      if (captured == null) continue;
      // Absent means not read yet; null or a text, read.
      final hashes = [
        for (final hash in _blobs(fields, prefix, added))
          if (!fields.containsKey('$textPrefix$hash')) hash,
      ];
      if (hashes.isEmpty || !StoredText.read(fields[NoteKeys.text]).editable) {
        continue;
      }
      notes.add((id: id, captured: DateTime.parse(captured), hashes: hashes));
    }
    final changeable = _changeable([for (final note in notes) note.id]);
    notes
      ..retainWhere((note) => changeable.contains(note.id))
      ..sort((a, b) => b.captured.compareTo(a.captured));
    return [
      for (final note in notes)
        for (final hash in note.hashes) (noteId: note.id, hash: hash),
    ];
  }

  /// Those of the Notes [ids] this Device may change
  /// ([SharedAreas.mayChange]), their Areas read once for all of them
  /// and a Note's entries only for a Member (obf-1069).
  Set<String> _changeable(List<String> ids) {
    if (ids.isEmpty) return const {};
    final scopes = store.scopesOf(ids);
    return {
      for (final id in ids)
        if (store.mayChangeIn(switch (scopes[id]) {
          null || personalScope => null,
          final area => area,
        }, () => store.history(id)))
          id,
    };
  }

  /// The Notes not in the trash, merged ones included, that hold a
  /// field starting with [prefix], a photo, a recording or a file, in
  /// the order [Store.entitiesOfType] lists Notes: only they can hold one
  /// waiting to be read, and finding them reads no other Note, which
  /// each change of the log made wait on all of them (#339).
  List<Note> _holding(String prefix) {
    final holding = {for (final (id, _) in store.fieldsWithPrefix(prefix)) id};
    return [
      for (final id in store.everOfType(NoteKeys.typeNote))
        if (holding.contains(id))
          if (byId(id) case final note? when !note.isTrashed) note,
    ];
  }

  /// Whether this Device may remove the photo [hash] of the Note
  /// [noteId], a merged one included: the photo is there, and the Note is
  /// this Device's to change ([SharedAreas.mayChange]).
  bool mayRemovePhoto(String noteId, String hash) {
    final note = byId(noteId);
    return note != null &&
        note.photos.contains(hash) &&
        store.mayChange(noteId);
  }

  /// Whether this Device may remove the voice recording [hash] of the
  /// Note [noteId], a merged one included: the recording is there, with
  /// or without a Transcript, and the Note is this Device's to change
  /// ([SharedAreas.mayChange]).
  bool mayRemoveRecording(String noteId, String hash) {
    final note = byId(noteId);
    return note != null &&
        note.recordings.contains(hash) &&
        store.mayChange(noteId);
  }

  /// Removes the photo [hash] from the Note [noteId]; nothing else
  /// changes, its text read out stays in the Note's text (ADR 0020,
  /// obf-1234). The edit syncs like any other; every Device lets the
  /// bytes go once no Note refers to them. Refused unless
  /// [mayRemovePhoto].
  void removePhoto(String noteId, String hash) {
    if (byId(noteId)?.photos.contains(hash) != true) {
      throw ArgumentError.value(hash, 'hash', 'not a photo of $noteId');
    }
    if (!mayRemovePhoto(noteId, hash)) {
      throw StateError('the photo $hash of $noteId may not be removed here');
    }
    store.append(noteId, NoteKeys.photo(hash), null);
    store.dropRemovedBlobs();
  }

  /// Removes the voice recording [hash] from the Note [noteId], as
  /// [removePhoto] removes a photo. Refused unless [mayRemoveRecording].
  void removeRecording(String noteId, String hash) {
    if (byId(noteId)?.recordings.contains(hash) != true) {
      throw ArgumentError.value(hash, 'hash', 'not a recording of $noteId');
    }
    if (!mayRemoveRecording(noteId, hash)) {
      throw StateError(
        'the recording $hash of $noteId may not be removed here',
      );
    }
    store.append(noteId, NoteKeys.audio(hash), null);
    store.dropRemovedBlobs();
  }

  /// Whether a Transcript or Photo Text says anything: an empty one
  /// means nothing was found.
  static bool _hasText(String? text) => text != null && text.trim().isNotEmpty;

  /// Files the Note [noteId] into the Area or Topic [placeId], out of
  /// wherever it was before. A Note Hidden from AI, by its own mark or
  /// its Area's, does not go into a Shared Area ([HiddenFromAiRefused],
  /// #267).
  void file(String noteId, String placeId) {
    _requireNote(noteId);
    if (!Places(store).isPlace(placeId)) {
      throw ArgumentError.value(placeId, 'placeId', 'not an Area or Topic');
    }
    final area = store.areaOf(placeId);
    if (area != null && store.isShared(area)) {
      store.refuseHiddenFromAi(store.hiddenFromAiBy(noteId));
    }
    store.append(noteId, NoteKeys.place, placeId);
  }

  /// Whether this Device may take the Note [noteId] out of its Area or
  /// Topic (#268): it shows filed in one that exists, and it is this
  /// Device's to change ([SharedAreas.mayChange]), as filing it was.
  bool mayUnfile(String noteId) =>
      byId(noteId)?.place != null && store.mayChange(noteId);

  /// Takes the Note [noteId] out of its Area or Topic, filed nowhere
  /// again: back in Unsorted unless something else keeps it out, such as
  /// a Routine it spawned. One entry clears the place [file] wrote;
  /// latest wins, so the user's other Devices follow. Refused unless
  /// [mayUnfile].
  void unfile(String noteId) {
    if (byId(noteId)?.place == null) {
      throw ArgumentError.value(noteId, 'noteId', 'not a filed Note');
    }
    if (!store.mayChange(noteId)) {
      throw StateError('$noteId may not be taken out of its place here');
    }
    store.append(noteId, NoteKeys.place, null);
  }

  /// Nudges the Note [noteId] [nudgeIn] from now instead of when it was
  /// set to before.
  void setNudge(String noteId, Duration nudgeIn) {
    _requireNote(noteId);
    final due = store.clock().toUtc().add(nudgeIn);
    store.append(noteId, NoteKeys.nudge, due.toIso8601String());
  }

  /// Fixes the text of the Note [noteId] in place. The old text stays in
  /// the log only. A text in a format this version does not know is
  /// never overwritten (ADR 0018).
  ///
  /// The text keeps the Note's format, or takes [format] when one is
  /// given; a formatted text stays formatted and a code text code,
  /// whatever [format] says (ADR 0033): [setFormat] changes them.
  void edit(String noteId, String text, {String? format}) {
    if (format != null) _requireFormat(format);
    final note = byId(noteId);
    if (note == null) {
      throw ArgumentError.value(noteId, 'noteId', 'not a Note');
    }
    if (!note.textEditable) {
      throw StateError('the text of $noteId is in a format not known here');
    }
    final written = switch (note.textFormat) {
      TextFormats.markdown || TextFormats.code => note.textFormat,
      _ => format ?? note.textFormat,
    };
    store.append(
      noteId,
      NoteKeys.text,
      StoredText.of(written, _boxed(_text(text), written)).encode(),
    );
  }

  /// Puts the text of the Note [noteId] in [format] as it is: a plain
  /// text becomes formatted, for its first format, and a plain or
  /// formatted text becomes code and back (#213). A formatted text never
  /// becomes plain, and nothing is written when the format is the same.
  /// Into code the text goes as it shows, each box in the glyph of its
  /// state and without its id; out of it, its glyphs become boxes.
  ///
  /// [noteId] may name a Section too, an Amend or a Note merged into
  /// another, whose text is put in [format] on its own, by the same rules
  /// (obf-1236); refused unless [mayEditSection].
  void setFormat(String noteId, String format) {
    _requireFormat(format);
    final note = byId(noteId);
    final ({String text, String shown, String format}) now;
    if (note != null && !note.isMerged) {
      if (!note.textEditable) {
        throw StateError('the text of $noteId is in a format not known here');
      }
      now = (text: note.text, shown: note.shownText, format: note.textFormat);
    } else {
      final section = _requireSection(noteId);
      now = (
        text: section.text,
        shown: section.shownText,
        format: section.textFormat,
      );
    }
    if (now.format == format ||
        (now.format == TextFormats.markdown && format == TextFormats.plain) ||
        now.text.trim().isEmpty) {
      return;
    }
    final text = format == TextFormats.code ? now.shown : now.text;
    // A Section keeps its text under the same key as a Note.
    store.append(
      noteId,
      NoteKeys.text,
      StoredText.of(format, _boxed(text, format)).encode(),
    );
  }

  /// Sets the language the Code text of the Note [noteId] is coloured
  /// by (obf-1036): the scope of a grammar, `source.rust`, or null or
  /// empty for none. Nothing is written when it is the same. It stays
  /// with the Note when its text is made plain or formatted, and counts
  /// again once it is code again.
  ///
  /// [noteId] may name a Section too, as for [setFormat]: each Section
  /// has its own language (obf-1236); refused unless [mayEditSection].
  void setCodeLanguage(String noteId, String? language) {
    final value = language == null || language.isEmpty ? null : language;
    final note = byId(noteId);
    final String? now;
    if (note != null && !note.isMerged) {
      now = note.codeLanguage;
    } else {
      now = _requireSection(noteId).codeLanguage;
    }
    if (now == value) return;
    // A Section keeps its language under the same key as a Note.
    store.append(noteId, NoteKeys.language, value);
  }

  /// The Section [id], an Amend or a Note merged into another, whose
  /// text this Device may change ([mayEditSection]).
  Section _requireSection(String id) {
    final section = this.section(id);
    if (section == null) {
      throw ArgumentError.value(id, 'noteId', 'not a Note or Section');
    }
    if (!mayEditSection(id)) {
      throw StateError('the text of $id may not be changed here');
    }
    return section;
  }

  /// When the text of the Note [noteId] was last set, by capture or edit;
  /// null when there is no such Note.
  DateTime? textSetAt(String noteId) {
    DateTime? latest;
    for (final e in store.history(noteId)) {
      if (e.field != NoteKeys.text) continue;
      if (latest == null || e.date.isAfter(latest)) latest = e.date;
    }
    return latest;
  }

  /// Amends the Note [noteId] with a new Section holding [text] in
  /// [format], captured at the store's now.
  Section amend(
    String noteId,
    String text, {
    String format = TextFormats.plain,
  }) {
    _requireFormat(format);
    _requireNote(noteId);
    if (!store.mayWriteIn(noteId)) {
      throw StateError('no role in the Shared Area of $noteId');
    }
    final trimmed = _text(text);
    final id = 'section:${Store.newId()}';
    final now = store.clock().toUtc();
    store.batch(() {
      store.append(id, SectionKeys.type, SectionKeys.typeSection, date: now);
      store.append(id, SectionKeys.note, noteId, date: now);
      store.append(id, SectionKeys.captured, now.toIso8601String(), date: now);
      store.append(
        id,
        SectionKeys.text,
        StoredText.of(format, _boxed(trimmed, format)).encode(),
        date: now,
      );
    });
    return _section(id) ??
        (throw StateError('$id does not read back after it was written'));
  }

  /// Whether this Device may edit the text of the Section [id], an Amend
  /// or a Note merged into another (#183), as the text of a Note: it is
  /// in a format known here (ADR 0018), and the Section is this Device's
  /// to change ([SharedAreas.mayChange]), its author's or, in a Shared
  /// Area, a Manager's.
  bool mayEditSection(String id) =>
      section(id)?.textEditable == true && store.mayChange(id);

  /// Fixes the text of the Section [id] in place, as [edit] fixes the
  /// text of a Note: a new entry on the Section, the old text stays in
  /// the log only, and the Section keeps its place and its Capture
  /// Context. The text keeps the Section's format, or takes [format]
  /// when one is given; a formatted text stays formatted (ADR 0033), and
  /// its bare glyphs become Boxes (ADR 0035). Nothing is written when
  /// the text stays as it is. Refused unless [mayEditSection].
  void editSection(String id, String text, {String? format}) {
    if (format != null) _requireFormat(format);
    final section = this.section(id);
    if (section == null) {
      throw ArgumentError.value(id, 'id', 'not a Section');
    }
    if (!mayEditSection(id)) {
      throw StateError('the text of $id may not be edited here');
    }
    final written = section.textFormat == TextFormats.markdown
        ? TextFormats.markdown
        : format ?? section.textFormat;
    // A Note merged into another keeps its text under the same key.
    final value = StoredText.of(written, _boxed(_text(text), written)).encode();
    if (value == store.current(id, SectionKeys.text)) return;
    store.append(id, SectionKeys.text, value);
  }

  /// Splits the part from [start] to [end] of the text of the Note or
  /// Section [id] out into a Note of its own (obf-1236), in one batch, and
  /// gives that Note. [id] is a Plain Note in the lists, or a Section, an
  /// Amend or a merged Note, of one, whose text is in a format known here
  /// and which this Device may change ([SharedAreas.mayChange],
  /// [mayEditSection]). [start] and [end] are offsets into its stored
  /// [Note.text], in UTF-16 code units; one inside a box, between its
  /// glyph and the end of its id, takes in the whole box.
  ///
  /// The part, as it shows ([Note.shownText]: each box in the glyph of
  /// its state, without its id), without blank lines at its ends, becomes
  /// a Note captured now, in the text format of the text and, for a Code
  /// text, its language, filed where the Note lies (the Note a Section
  /// belongs to), Unsorted when that is; a formatted text's glyphs become
  /// boxes of their own. It carries the Hidden from AI mark when the Note,
  /// the Section's Note or the merged Note carries one of its own. The
  /// text keeps the rest, its boxes with their ids, the blank lines the
  /// cut leaves taken down to one, and a whole line cut out leaves none.
  /// An image placed in a formatted text (ADR 0060) stays in it: its
  /// photo is the Note's. A doodle (ADR 0061) lies in the text and goes
  /// with its words; an arrow with one end on each side hangs nothing.
  ///
  /// Refused for a range that is empty, outside the text or splitting a
  /// character, holds nothing but blanks, or holds all the words of the
  /// text, so nothing would stay; for a Note of another Kind, in the
  /// trash or merged into one, and for a text this Device may not change.
  Note splitToOwnNote(String id, int start, int end) {
    final note = byId(id);
    final kinds = NoteKinds(store);
    final ({
      String text,
      String format,
      List<ShownBox> boxes,
      String? language,
      String? place,
      List<String> marked,
    })
    from;
    if (note != null && !note.isMerged) {
      if (note.isTrashed || kinds.of(id) != NoteKind.plain) {
        throw ArgumentError.value(id, 'id', 'not a Plain Note in the lists');
      }
      if (!note.textEditable) {
        throw StateError('the text of $id is in a format not known here');
      }
      if (!store.mayChange(id)) {
        throw StateError('the text of $id may not be changed here');
      }
      from = (
        text: note.text,
        format: note.textFormat,
        boxes: note.boxes,
        language: note.codeLanguage,
        place: note.place,
        marked: [id],
      );
    } else {
      final section = this.section(id);
      final held = section == null ? null : byId(section.noteId);
      final owner = switch (held?.mergedInto) {
        final into? => byId(into),
        null => held,
      };
      if (section == null ||
          held == null ||
          owner == null ||
          owner.isTrashed ||
          kinds.of(owner.id) != NoteKind.plain ||
          (note != null && kinds.of(id) != NoteKind.plain)) {
        throw ArgumentError.value(id, 'id', 'not a Section of a Plain Note');
      }
      if (!mayEditSection(id)) {
        throw StateError('the text of $id may not be changed here');
      }
      from = (
        text: section.text,
        format: section.textFormat,
        boxes: section.boxes,
        language: section.codeLanguage,
        place: owner.place,
        marked: {id, held.id, owner.id}.toList(),
      );
    }
    final text = from.text;
    if (start < 0 ||
        end > text.length ||
        start >= end ||
        _splitsPair(text, start) ||
        _splitsPair(text, end)) {
      throw RangeError('$start to $end is no part of the text of $id');
    }
    for (final b in from.boxes) {
      if (b.sourceStart < start && start < b.sourceEnd) start = b.sourceStart;
      if (b.sourceStart < end && end < b.sourceEnd) end = b.sourceEnd;
    }
    // The images in the part stay, each with its line break, and the
    // blank lines are taken down where something was cut.
    final moved = StringBuffer();
    var rest = text.substring(0, start);
    var at = start;
    void keep(int from, int to) {
      moved.write(text.substring(at, from));
      final kept = text.substring(from, to);
      rest = from > at ? _cut(rest, kept) : '$rest$kept';
      at = to;
    }

    if (from.format == TextFormats.markdown) {
      for (final image in MarkdownImages.all(text)) {
        var to = image.end;
        if (text.startsWith('\r\n', to)) {
          to += 2;
        } else if (text.startsWith('\n', to)) {
          to += 1;
        }
        final kept = (image.start < at ? at : image.start, to > end ? end : to);
        if (kept.$1 < kept.$2) keep(kept.$1, kept.$2);
      }
    }
    keep(end, text.length);
    final part = _blankLinesOff(_shownText(moved.toString(), true, from.boxes));
    if (!_hasWords(part)) {
      throw ArgumentError.value(id, 'id', 'nothing but blanks marked');
    }
    if (!_hasWords(rest)) {
      throw ArgumentError.value(id, 'id', 'all of its text marked');
    }
    final hidden = from.marked.any(store.isMarkedHiddenFromAi);
    final made = store.batch(() {
      final made = capture(part, format: from.format, place: from.place);
      if (from.format == TextFormats.code && from.language != null) {
        store.append(made.id, NoteKeys.language, from.language);
      }
      if (hidden) {
        store.append(
          HiddenFromAiKeys.of(made.id),
          HiddenFromAiKeys.hidden,
          HiddenFromAiKeys.on,
        );
      }
      // A Section keeps its text under the same key as a Note.
      store.append(
        id,
        NoteKeys.text,
        StoredText.of(from.format, _boxed(_text(rest), from.format)).encode(),
      );
      return made.id;
    });
    return byId(made) ??
        (throw StateError('$made does not read back after it was written'));
  }

  /// Whether [at] lies between the two halves of a character of [text]
  /// written as a surrogate pair.
  static bool _splitsPair(String text, int at) =>
      at > 0 &&
      at < text.length &&
      (text.codeUnitAt(at - 1) & 0xFC00) == 0xD800 &&
      (text.codeUnitAt(at) & 0xFC00) == 0xDC00;

  /// Whether [c] is a space, a tab or a line break: all [_hasWords],
  /// [_blankLinesOff] and [_cut] take as blank, the same in both cores.
  static bool _blank(int c) => c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

  /// Whether [text] holds anything but blanks ([_blank]).
  static bool _hasWords(String text) => text.codeUnits.any((c) => !_blank(c));

  /// [text] without the blank lines it starts with and the blanks it
  /// ends with; its first line keeps its indent.
  static String _blankLinesOff(String text) {
    var from = 0;
    var i = 0;
    while (i < text.length && _blank(text.codeUnitAt(i))) {
      if (text.codeUnitAt(i) == 0x0A) from = i + 1;
      i++;
    }
    if (i == text.length) return '';
    var to = text.length;
    while (to > from && _blank(text.codeUnitAt(to - 1))) {
      to--;
    }
    return text.substring(from, to);
  }

  /// The text left of [before] and [after] once a part between them was
  /// cut out: as they are when the cut was inside a line; else the blank
  /// lines around the cut taken down to one, the line breaks of a whole
  /// line cut out to one, the indent of the first line after kept.
  static String _cut(String before, String after) {
    var to = before.length;
    var breaks = 0;
    while (to > 0 && _blank(before.codeUnitAt(to - 1))) {
      if (before.codeUnitAt(to - 1) == 0x0A) breaks++;
      to--;
    }
    var from = 0;
    for (var i = 0; i < after.length && _blank(after.codeUnitAt(i)); i++) {
      if (after.codeUnitAt(i) == 0x0A) {
        breaks++;
        from = i + 1;
      }
    }
    if (breaks == 0) return '$before$after';
    final left = before.substring(0, to);
    final right = after.substring(from);
    if (left.isEmpty) return right;
    if (!_hasWords(right)) return left;
    final whole =
        before.endsWith('\n') &&
        (after.startsWith('\n') || after.startsWith('\r\n'));
    if (whole) breaks--;
    return '$left${'\n' * (breaks > 2 ? 2 : breaks)}$right';
  }

  /// Merges the Note [noteId] into the Note [intoId]: it becomes a dated
  /// Section of it, with its own Capture Context, and leaves every list
  /// and Unsorted. Hidden and shared do not meet (#267): a Note Hidden
  /// from AI does not merge into a Note of a Shared Area, nor a Note of a
  /// Shared Area into a hidden one ([HiddenFromAiRefused]).
  ///
  /// Nothing is copied: the merged Note keeps its entity and only points
  /// at its target, which shows it as a Section. Whatever belongs to it,
  /// its Sections and whatever reaches it from other Devices after the
  /// Merge included, travels along.
  ///
  /// Only Notes whose Kinds fit merge ([mayMergeInto], obf-1236); the
  /// others are refused with an [ArgumentError]. A Checklist or Shopping
  /// List merged into one of its kind gives it its Lines, and a Plain
  /// Note merged into one the lines of its text (obf-1350), in the same
  /// batch ([moveMergedLines]).
  void merge(String noteId, String intoId) {
    _requireMergeable(noteId, intoId);
    if (!_kindsMerge(noteId, intoId)) {
      throw ArgumentError.value(noteId, 'noteId', 'may not merge by its kind');
    }
    refuseHiddenMerge([noteId], intoId);
    store.batch(() {
      store.append(noteId, NoteKeys.merged, intoId);
      moveMergedLines(store, [noteId], intoId);
    });
  }

  /// Merges the Note [noteId] into the Note [intoId] as [merge] does,
  /// whatever their Kinds, and moves no Line: for a voice capture that
  /// stays on a Shopping List as a Section (#311). Refused as [merge]
  /// refuses but for the Kinds.
  @internal
  void mergeAsSection(String noteId, String intoId) {
    _requireMergeable(noteId, intoId);
    refuseHiddenMerge([noteId], intoId);
    store.append(noteId, NoteKeys.merged, intoId);
  }

  /// Refuses to merge [noteId] into [intoId] unless both are Notes in the
  /// lists and two of them.
  void _requireMergeable(String noteId, String intoId) {
    for (final (id, name) in [(noteId, 'noteId'), (intoId, 'intoId')]) {
      final note = byId(id);
      if (note == null || note.isTrashed || note.isMerged) {
        throw ArgumentError.value(id, name, 'not a Note in the lists');
      }
    }
    if (noteId == intoId) {
      throw ArgumentError.value(intoId, 'intoId', 'the Note itself');
    }
  }

  /// Whether the Note [noteId] ever merges by its Kind (obf-1236): a
  /// Plain Note, a Checklist, a Shopping List and a Login do; a Tally, a
  /// Session, a Person (ADR 0075) and an Account (ADR 0078) never. The
  /// apps show no Merge into… for one that never does. False for no Note.
  bool kindMerges(String noteId) =>
      byId(noteId) != null &&
      switch (NoteKinds(store).of(noteId)) {
        NoteKind.plain ||
        NoteKind.checklist ||
        NoteKind.shoppingList ||
        NoteKind.login => true,
        NoteKind.tally ||
        NoteKind.session ||
        NoteKind.person ||
        NoteKind.account => false,
      };

  /// Whether this Device may merge the Note [noteId] into the Note
  /// [intoId] (obf-1236): both in the lists, two of them, [noteId] this
  /// Device's to change ([SharedAreas.mayChange]), Hidden from AI and a
  /// Shared Area not meeting ([merge]), and their Kinds fitting: a Plain
  /// Note into a Plain Note, of any text format, and into a Checklist or
  /// Shopping List where this Device may add Lines to it and its text is
  /// in a format known here (obf-1350); a Checklist or Shopping List into
  /// a Checklist or Shopping List, either into the other too (obf-1351),
  /// whose Lines move, where this Device may add Lines to the target and both lie in
  /// one Area or neither in a Shared Area, as a Line is judged by the
  /// Area of the Note it was made in; a Login into a Login of the same
  /// account ([Logins.sameAccount]). A Tally, a Session, a Person (ADR
  /// 0075) and an Account (ADR 0078) never merge, nor any other pair.
  /// What the apps offer under Merge into….
  bool mayMergeInto(String noteId, String intoId) {
    if (noteId == intoId) return false;
    for (final id in [noteId, intoId]) {
      final note = byId(id);
      if (note == null || note.isTrashed || note.isMerged) return false;
    }
    if (!store.mayChange(noteId) || !_kindsMerge(noteId, intoId)) {
      return false;
    }
    try {
      refuseHiddenMerge([noteId], intoId);
    } on HiddenFromAiRefused {
      return false;
    }
    return true;
  }

  /// Whether the Kinds of [noteId] and [intoId] let the one merge into
  /// the other ([mayMergeInto]).
  bool _kindsMerge(String noteId, String intoId) {
    final kinds = NoteKinds(store);
    final kind = kinds.of(noteId);
    final into = kinds.of(intoId);
    // A Plain Note into a list gives it its text's lines as new Lines
    // (obf-1350), made in the list: no Line moves Areas.
    if (kind == NoteKind.plain &&
        (into == NoteKind.checklist || into == NoteKind.shoppingList)) {
      return store.mayWriteIn(intoId) && byId(noteId)?.textEditable == true;
    }
    // A Checklist and a Shopping List merge into each other (obf-1351).
    const lists = [NoteKind.checklist, NoteKind.shoppingList];
    if (into != kind && !(lists.contains(kind) && lists.contains(into))) {
      return false;
    }
    switch (kind) {
      case NoteKind.plain:
        return true;
      case NoteKind.checklist || NoteKind.shoppingList:
        if (!store.mayWriteIn(intoId)) return false;
        final (from, into) = (store.areaOf(noteId), store.areaOf(intoId));
        return from == into ||
            !((from != null && store.isShared(from)) ||
                (into != null && store.isShared(into)));
      case NoteKind.login:
        final logins = Logins(store);
        final (a, b) = (logins.byNote(noteId), logins.byNote(intoId));
        return a != null && b != null && Logins.sameAccount(a, b);
      case NoteKind.tally ||
          NoteKind.session ||
          NoteKind.person ||
          NoteKind.account:
        return false;
    }
  }

  /// Throws [HiddenFromAiRefused] when merging [noteIds] into [intoId]
  /// would put something Hidden from AI together with a Shared Area: a
  /// hidden Note into a Note of one, by the marks that hide it, or a Note
  /// of one into a hidden Note, by the marks that hide the target. The
  /// marks of all of them, sorted, each once. A Join of two Persons
  /// refuses the same (obf-1281).
  @internal
  void refuseHiddenMerge(List<String> noteIds, String intoId) {
    final marks = store.hiddenFromAiMarks();
    if (marks.isEmpty) return;
    bool shared(String id) {
      final area = store.areaOf(id);
      return area != null && store.isShared(area);
    }

    final found = <String>{};
    final intoShared = shared(intoId);
    final intoHidden = store.hiddenFromAiBy(intoId, marks);
    for (final id in noteIds) {
      if (intoShared) found.addAll(store.hiddenFromAiBy(id, marks));
      if (intoHidden.isNotEmpty && shared(id)) found.addAll(intoHidden);
    }
    store.refuseHiddenFromAi(found.toList()..sort());
  }

  /// Whether this Device may undo the Merge of the Note [noteId] (#268):
  /// it shows merged into another, and it is this Device's to change
  /// ([SharedAreas.mayChange]), in no Area or one it manages, or as a
  /// Member when they made it.
  bool mayUndoMerge(String noteId) =>
      byId(noteId)?.isMerged == true && store.mayChange(noteId);

  /// Undoes the Merge of the Note [noteId]: it stands alone again, in
  /// the lists and where it was filed, with its Sections, Routines,
  /// Reminders and Frogs, all of which never left it. One entry clears
  /// the pointer [merge] wrote; latest wins, so the user's other Devices
  /// follow. A list takes back the Lines its Merge moved, in the same
  /// batch ([returnMergedLines], obf-1236). Refused unless [mayUndoMerge].
  void undoMerge(String noteId) {
    if (byId(noteId)?.isMerged != true) {
      throw ArgumentError.value(noteId, 'noteId', 'not a merged Note');
    }
    if (!store.mayChange(noteId)) {
      throw StateError('the Merge of $noteId may not be undone here');
    }
    store.batch(() => _unmerge(noteId));
  }

  /// Clears the pointer of the merged Note [noteId] and takes back the
  /// Lines its Merge moved into the Note it pointed at.
  void _unmerge(String noteId) {
    final into = store.current(noteId, NoteKeys.merged);
    store.append(noteId, NoteKeys.merged, null);
    if (into == null) return;
    if (parseListKind(store.current(noteId, ChecklistKeys.kind)) != null) {
      returnMergedLines(store, noteId, into);
    } else {
      // A Plain Note merged into a list (obf-1350).
      takeBackMergedText(store, noteId, into);
    }
  }

  /// Merges every Note of [noteIds] into the Note [intoId] in one batch
  /// (#273), each as [merge] does: all of them or, when one is refused,
  /// none. A Note named twice merges once. Refused for the target among
  /// [noteIds], a Note or target not in the lists, a Note this Device may
  /// not change ([SharedAreas.mayChange]), a Note whose Kind does not fit
  /// the target's ([mayMergeInto], obf-1236), and what is Hidden from AI
  /// meeting a Shared Area as for [merge]. The Lines of the lists move
  /// after every pointer is written ([moveMergedLines]). Gives the Notes
  /// merged, in the order named, for [undoMergeAll].
  List<String> mergeAll(Iterable<String> noteIds, String intoId) {
    final ids = noteIds.toSet().toList();
    for (final (id, name) in [
      for (final id in ids) (id, 'noteIds'),
      (intoId, 'intoId'),
    ]) {
      final note = byId(id);
      if (note == null || note.isTrashed || note.isMerged) {
        throw ArgumentError.value(id, name, 'not a Note in the lists');
      }
    }
    if (ids.contains(intoId)) {
      throw ArgumentError.value(intoId, 'intoId', 'among the Notes merged');
    }
    for (final id in ids) {
      if (!store.mayChange(id)) {
        throw StateError('$id may not be merged here');
      }
    }
    for (final id in ids) {
      if (!_kindsMerge(id, intoId)) {
        throw ArgumentError.value(id, 'noteIds', 'may not merge by its kind');
      }
    }
    refuseHiddenMerge(ids, intoId);
    store.batch(() {
      for (final id in ids) {
        store.append(id, NoteKeys.merged, intoId);
      }
      moveMergedLines(store, ids, intoId);
    });
    return ids;
  }

  /// Undoes the Merge of each Note of [noteIds] in one batch, as
  /// [undoMerge] does for each one that [mayUndoMerge]; the others, which
  /// a sync or another step got to first, are left as they are. Gives the
  /// Notes that stand alone again.
  List<String> undoMergeAll(Iterable<String> noteIds) {
    final undone = <String>[];
    store.batch(() {
      for (final id in noteIds.toSet()) {
        if (!mayUndoMerge(id)) continue;
        _unmerge(id);
        undone.add(id);
      }
    });
    return undone;
  }

  /// The Sections of the Note [noteId], oldest first: its Amends, the
  /// Notes merged into it, and their Amends.
  List<Section> sections(String noteId) {
    // Only a Note that was merged can be merged into this one, and only
    // a Section that once named one of them can belong to it: the others
    // are not read, which made opening a Note wait on all of them
    // (#339). In the order every Note and Section is listed in.
    final wasMerged = {
      for (final (id, _) in store.fieldsWithPrefix(NoteKeys.merged)) id,
    };
    final merged = {
      for (final id in store.everOfType(NoteKeys.typeNote))
        if (wasMerged.contains(id) && _mergedInto(id) == noteId) id,
    };
    final owners = {noteId, ...merged};
    final named = {
      for (final owner in owners) ...store.everWith(SectionKeys.note, owner),
    };
    final sections = [
      for (final id in merged)
        if (byId(id) case final note?) _merged(note, noteId),
      for (final id in store.everOfType(SectionKeys.typeSection))
        if (named.contains(id) &&
            owners.contains(store.current(id, SectionKeys.note)))
          ?_section(id, noteId: noteId),
    ];
    sections.sort((a, b) => a.context.captured.compareTo(b.context.captured));
    return sections;
  }

  /// The Sections of each Note of [noteIds], exactly as [sections] gives
  /// them, read in one pass over the Notes and Sections: for a list that
  /// shows many Notes in full (#114). Every id asked for is a key, one
  /// that is not a Note with the Sections that name it, if any.
  Map<String, List<Section>> sectionsOf(Iterable<String> noteIds) {
    final of = {for (final id in noteIds) id: <Section>[]};
    // Every Note's fields, and the histories of the Sections and of the
    // Notes merged into them, each read once for all of them however
    // many there are (obf-1069).
    final pass = _Pass(store);
    // Where each Note merged into one of them shows: its Amends show
    // there as well as under itself.
    final into = <String, String>{};
    final merged = <(String, Map<String, String?>)>[];
    for (final id in pass.ever) {
      final held = pass.notes[id];
      if (held == null) continue;
      final end = _mergedInto(id, pass);
      if (end == null || !of.containsKey(end)) continue;
      into[id] = end;
      merged.add((id, held));
    }
    final sections = store.everOfType(SectionKeys.typeSection);
    final histories = store.historiesOf([...into.keys, ...sections]);
    for (final (id, held) in merged) {
      final end = into[id];
      final list = of[end];
      if (end == null || list == null) continue;
      if (_note(id, held, pass) case final note?) {
        list.add(_merged(note, end, histories[id] ?? const []));
      }
    }
    for (final id in sections) {
      final history = histories[id] ?? const <Entry>[];
      final fields = Store.latestFields(history);
      // As [Store.entitiesOfType] lists them.
      if (fields[SectionKeys.type] != SectionKeys.typeSection) continue;
      final owner = fields[SectionKeys.note];
      if (owner == null) continue;
      for (final noteId in [owner, ?into[owner]]) {
        final list = of[noteId];
        if (list == null) continue;
        if (_section(
              id,
              noteId: noteId,
              fields: fields,
              history: history,
              pass: pass,
            )
            case final section?) {
          list.add(section);
        }
      }
    }
    for (final list in of.values) {
      list.sort((a, b) => a.context.captured.compareTo(b.context.captured));
    }
    return of;
  }

  /// The Note [note], merged into [noteId], as a Section of it; its
  /// edits told by [history] when given.
  Section _merged(Note note, String noteId, [List<Entry>? history]) {
    final edit = _lastEdit(note.id, history);
    return Section(
      id: note.id,
      noteId: noteId,
      text: note.text,
      textFormat: note.textFormat,
      textVersion: note.textVersion,
      textEditable: note.textEditable,
      context: note.context,
      photos: note.photos,
      recordings: note.recordings,
      transcripts: note.transcripts,
      photoTexts: note.photoTexts,
      removedPhotos: note.removedPhotos,
      removedRecordings: note.removedRecordings,
      removedTranscripts: note.removedTranscripts,
      removedPhotoTexts: note.removedPhotoTexts,
      attachments: note.attachments,
      attachmentTexts: note.attachmentTexts,
      removedAttachments: note.removedAttachments,
      removedAttachmentTexts: note.removedAttachmentTexts,
      boxes: note.boxes,
      codeLanguage: note.codeLanguage,
      modified: edit?.at,
      editedBy: edit?.by,
    );
  }

  /// When the text of the Note or Section [id] was last edited, as
  /// [Section.modified] says it (#183), as the desktop core's
  /// `text_edited`; null while it was never edited.
  DateTime? textEdited(String id) => _lastEdit(id)?.at;

  /// When the text of the Note or Section [id] was last edited, and who
  /// edited it (#183): the text that wins by latest wins, among those that
  /// count, once there is more than one; null while there is only the
  /// text it was captured with. Ordered by latest wins, not by the log,
  /// so every Device finds the same.
  ({DateTime at, Profile? by})? _lastEdit(String id, [List<Entry>? history]) {
    Entry? latest;
    var texts = 0;
    for (final e in history ?? store.history(id)) {
      if (e.field != SectionKeys.text) continue;
      texts++;
      if (latest == null || Store.latestWins(e, latest) > 0) latest = e;
    }
    if (latest == null || texts < 2) return null;
    return (at: latest.date, by: store.editorOf(id, latest.device));
  }

  /// Records where the Note or Section [id] was captured. The position
  /// arrives after Capture, so it is attached later and never holds the
  /// Note back.
  void locate(String id, Coordinates location) {
    final field = switch (store.current(id, NoteKeys.type)) {
      NoteKeys.typeNote => NoteKeys.location,
      SectionKeys.typeSection => SectionKeys.location,
      _ => throw ArgumentError.value(id, 'id', 'not a Note or Section'),
    };
    store.append(id, field, location.encode());
  }

  /// Records the calendar events running and the Bluetooth devices
  /// connected when the Note or Section [id] was captured. Like the
  /// position they are looked up while capturing and attached when they
  /// arrive; an empty or missing list writes nothing.
  void attachContext(
    String id, {
    List<String> calendarEvents = const [],
    List<String> bluetoothDevices = const [],
  }) {
    final type = store.current(id, NoteKeys.type);
    if (type != NoteKeys.typeNote && type != SectionKeys.typeSection) {
      throw ArgumentError.value(id, 'id', 'not a Note or Section');
    }
    store.batch(() {
      if (calendarEvents.isNotEmpty) {
        store.append(id, NoteKeys.calendar, jsonEncode(calendarEvents));
      }
      if (bluetoothDevices.isNotEmpty) {
        store.append(id, NoteKeys.bluetooth, jsonEncode(bluetoothDevices));
      }
    });
  }

  /// Whether this Device may remove [detail] from the Capture Context of
  /// the Note or Section [id], a merged Note included: it shows there,
  /// and the Note or Section is this Device's to change
  /// ([SharedAreas.mayChange]).
  bool mayRemoveCaptured(String id, CapturedDetail detail) =>
      _capturedOf(id)?.holds(detail) == true && store.mayChange(id);

  /// Removes [detail] from the Capture Context of the Note or Section
  /// [id] (ADR 0037): its fields set to null, an edit like any other,
  /// signed, synced and judged by the roles of a Shared Area. The capture
  /// time and every other detail stay. Refused unless
  /// [mayRemoveCaptured].
  void removeCaptured(String id, CapturedDetail detail) {
    if (_capturedOf(id) == null) {
      throw ArgumentError.value(id, 'id', 'not a Note or Section');
    }
    if (!mayRemoveCaptured(id, detail)) {
      throw StateError('the ${detail.name} of $id may not be removed here');
    }
    store.batch(() {
      for (final field in _capturedFields(detail)) {
        store.append(id, field, null);
      }
    });
  }

  /// The fields [detail] is kept under, on a Note and a Section alike;
  /// the app's label goes with its package.
  static List<String> _capturedFields(CapturedDetail detail) =>
      switch (detail) {
        CapturedDetail.place => const [NoteKeys.location],
        CapturedDetail.event => const [NoteKeys.calendar],
        CapturedDetail.device => const [NoteKeys.bluetooth],
        CapturedDetail.app => const [
          NoteKeys.sourcePackage,
          NoteKeys.sourceLabel,
        ],
      };

  /// The Capture Context of the Note or Section [id], or null when it is
  /// neither.
  CaptureContext? _capturedOf(String id) =>
      switch (store.current(id, NoteKeys.type)) {
        NoteKeys.typeNote => byId(id)?.context,
        SectionKeys.typeSection => _section(id)?.context,
        _ => null,
      };

  /// Sets the Importance of the Note [noteId].
  void setImportance(String noteId, Importance importance) {
    _requireNote(noteId);
    store.append(noteId, NoteKeys.importance, importance.name);
  }

  /// Moves the Note [noteId] to the trash: it leaves every list and
  /// Unsorted, and can be restored until [trashKeep] has passed.
  void trash(String noteId) {
    _requireNote(noteId);
    store.append(
      noteId,
      NoteKeys.trashed,
      store.clock().toUtc().toIso8601String(),
    );
  }

  /// Removes the Note [noteId] for good, without the trash, as purging
  /// does: for a Note just captured whose content went elsewhere, such as
  /// a capture sorted into a Shopping List (#124). Refused for a Note that
  /// spawned something, which would be left without its Note, and where
  /// this Device may not change it.
  void discard(String noteId) {
    final note = byId(noteId);
    if (note == null) {
      throw ArgumentError.value(noteId, 'noteId', 'not a Note');
    }
    if (note.spawned || !store.mayChange(noteId)) {
      throw StateError('$noteId may not be discarded');
    }
    store.append(noteId, NoteKeys.type, null);
  }

  /// Brings the Note [noteId] back from the trash, to where it was filed.
  void restore(String noteId) {
    _requireNote(noteId);
    store.append(noteId, NoteKeys.trashed, null);
  }

  /// When the trashed [note] is purged; null when it is not in the trash.
  DateTime? purgeAt(Note note) => note.trashed?.add(trashKeep);

  /// The Notes in the trash that can still be restored, most recently
  /// deleted first.
  List<Note> trashed() {
    final now = store.clock().toUtc();
    final notes = [
      for (final id in store.entitiesOfType(NoteKeys.typeNote))
        if (byId(id) case final note?)
          if (!note.isMerged)
            if (purgeAt(note) case final at? when now.isBefore(at)) note,
    ];
    notes.sort(
      (a, b) => (b.trashed ?? b.captured).compareTo(a.trashed ?? a.captured),
    );
    return notes;
  }

  /// Purges every Note that has been in the trash for [trashKeep], with
  /// its Sections, the Notes merged into it included, and every Amend's
  /// Section deleted on its own as long (obf-1349). The log keeps their
  /// entries; nothing shows them again.
  void purgeTrash() {
    final now = store.clock().toUtc();
    store.batch(() {
      for (final id in purgeable(due: now)) {
        purge(id);
      }
      // An Amend's Section deleted on its own (obf-1349).
      for (final id in purgeableSections(due: now)) {
        store.append(id, SectionKeys.type, null);
      }
    });
  }

  /// The Notes in the trash a purge removes, by id: with [due], those
  /// that have been there for [trashKeep] by then; without, every one,
  /// as "Empty the trash now" removes them (obf-1095).
  @internal
  List<String> purgeable({DateTime? due}) => [
    for (final id in store.entitiesOfType(NoteKeys.typeNote))
      // A merged Note goes with its target, never on its own.
      if (byId(id) case final note? when !note.isMerged)
        if (purgeAt(note) case final at? when due == null || !due.isBefore(at))
          // In the trash in the log, not only in a change still to be
          // accepted or rejected (ADR 0022): rejected, it is back.
          if (store.logged(id, NoteKeys.trashed) != null)
            // What this Device may not change in a Shared Area waits for
            // someone who may: written here, it would be ignored every
            // time.
            if (store.mayChange(id)) id,
  ];

  /// Purges the Note [id] with its Sections, the Notes merged into it
  /// included, given as [sections] reads them where they were read for
  /// many Notes at once; returns the entities it took the type of, the
  /// Note last. The log keeps their entries.
  @internal
  List<String> purge(String id, {List<Section>? sections}) {
    final gone = <String>[];
    // A merged Note's Section is the Note itself; both keep their type
    // under the same key.
    for (final section in sections ?? this.sections(id)) {
      if (store.mayChange(section.id)) {
        store.append(section.id, SectionKeys.type, null);
        gone.add(section.id);
      }
    }
    // Its Sections in the trash go with it (obf-1349).
    for (final section in _trashedSectionsOf(id)) {
      if (store.mayChange(section)) {
        store.append(section, SectionKeys.type, null);
        gone.add(section);
      }
    }
    store.append(id, NoteKeys.type, null);
    return gone..add(id);
  }

  /// The Amends of the Note [noteId] in the trash, by id, sorted
  /// (obf-1349).
  List<String> _trashedSectionsOf(String noteId) => [
    for (final id in store.everWith(SectionKeys.note, noteId))
      if (store.currentFields(id) case final fields
          when fields[SectionKeys.type] == SectionKeys.typeSection &&
              fields[SectionKeys.note] == noteId &&
              fields[SectionKeys.trashed] != null)
        id,
  ]..sort();

  /// Whether this Device may delete the Section [id] (obf-1349): an
  /// Amend's Section shown under its Note, or a Note merged into another
  /// ([mayUndoMerge]), that this Device may change
  /// ([SharedAreas.mayChange]), as for its text.
  bool mayDeleteSection(String id) => id.startsWith('note:')
      ? mayUndoMerge(id)
      : _section(id) != null && store.mayChange(id);

  /// Moves the Amend's Section [id] to the trash (obf-1349): it leaves its
  /// Note and can be restored until [trashKeep] has passed. A merged
  /// Note's Section goes as the Note it is ([Routines.trashMergedNote]).
  /// Refused unless [mayDeleteSection].
  void deleteSection(String id) {
    if (id.startsWith('note:') || !mayDeleteSection(id)) {
      throw StateError('the Section $id may not be deleted here');
    }
    store.append(
      id,
      SectionKeys.trashed,
      store.clock().toUtc().toIso8601String(),
    );
  }

  /// Brings the Amend's Section [id] back from the trash, to its place in
  /// its Note (obf-1349). Refused for one not in the trash or that this
  /// Device may not change.
  void restoreSection(String id) {
    final fields = store.currentFields(id);
    if (fields[SectionKeys.type] != SectionKeys.typeSection ||
        fields[SectionKeys.trashed] == null) {
      throw ArgumentError.value(id, 'id', 'not a Section in the trash');
    }
    if (!store.mayChange(id)) {
      throw StateError('the Section $id may not be restored here');
    }
    store.append(id, SectionKeys.trashed, null);
  }

  /// The Amends' Sections in the trash that can still be restored, most
  /// recently deleted first (obf-1349): those whose Note is there and not
  /// in the trash itself, with which they would come back.
  List<TrashedSection> trashedSections() {
    final now = store.clock().toUtc();
    final found = <TrashedSection>[];
    for (final id in store.entitiesOfType(SectionKeys.typeSection)) {
      final fields = store.currentFields(id);
      final at = DateTime.tryParse(fields[SectionKeys.trashed] ?? '');
      if (at == null || !now.isBefore(at.add(trashKeep))) continue;
      final note = byId(fields[SectionKeys.note] ?? '');
      if (note == null || note.isTrashed) continue;
      final section = _section(id, fields: fields, trashedToo: true);
      if (section == null) continue;
      found.add(TrashedSection(section: section, note: note, trashed: at));
    }
    found.sort((a, b) => b.trashed.compareTo(a.trashed));
    return found;
  }

  /// The Amends' Sections in the trash a purge removes, by id (obf-1349):
  /// with [due], those that have been there for [trashKeep] by then;
  /// without, every one, as "Empty the trash now" removes them. As for
  /// [purgeable], only those in the trash in the log that this Device may
  /// change; one whose Note is in the trash goes with it, not here.
  @internal
  List<String> purgeableSections({DateTime? due}) => [
    for (final id in store.entitiesOfType(SectionKeys.typeSection))
      if (DateTime.tryParse(store.current(id, SectionKeys.trashed) ?? '')
          case final at? when due == null || !due.isBefore(at.add(trashKeep)))
        if (store.logged(id, SectionKeys.trashed) != null)
          if (byId(store.current(id, SectionKeys.note) ?? '')?.isTrashed !=
              true)
            if (store.mayChange(id)) id,
  ];

  /// The Note [id], trashed or not, or null when there is none.
  Note? byId(String id) => _note(id, store.currentFields(id));

  /// The Notes of [ids], trashed or not, by id, each as [byId] reads it;
  /// an id that is no Note is left out. Read in one pass for all of
  /// them, not once per Note (obf-1069); the current fields of the
  /// entities in [read], as [Store.currentFieldsOf] gives them, are not
  /// read again.
  Map<String, Note> byIds(
    Iterable<String> ids, {
    Map<String, Map<String, String?>> read = const {},
  }) {
    final pass = _Pass.of(store, ids, read);
    return {
      for (final id in pass.ever)
        if (pass.notes[id] case final held?) id: ?_note(id, held, pass),
    };
  }

  /// What [Store.currentFieldsOf] gives for each of [entities]; those of
  /// the Notes taken from the pass over every Note where one is kept
  /// (obf-1069), not read again.
  @internal
  Map<String, Map<String, String?>> currentFieldsOf(Iterable<String> entities) {
    final pass = store.workedOutHeld<_Pass>(_Pass);
    if (pass == null) return store.currentFieldsOf(entities);
    final rest = <String>[];
    final out = <String, Map<String, String?>>{};
    for (final id in entities) {
      if (pass.notes[id] case final fields?) {
        out[id] = fields;
      } else {
        rest.add(id);
      }
    }
    return out..addAll(store.currentFieldsOf(rest));
  }

  /// The Note [id] made of its current [fields], as [byId] reads it;
  /// what [pass] read once for a list of many Notes is not read again.
  Note? _note(String id, Map<String, String?> fields, [_Pass? pass]) {
    if (fields[NoteKeys.type] != NoteKeys.typeNote) return null;
    final captured = fields[NoteKeys.captured];
    if (captured == null) return null;
    // A place that is gone leaves the Note Unsorted.
    final place = fields[NoteKeys.place];
    final trashed = fields[NoteKeys.trashed];
    final text = StoredText.read(fields[NoteKeys.text]);
    final transcripts = _texts(fields, NoteKeys.transcriptPrefix);
    final photoTexts = _texts(fields, NoteKeys.ocrPrefix);
    final photos = _blobs(fields, NoteKeys.photoPrefix, NoteKeys.photoAdded);
    final recordings = _blobs(
      fields,
      NoteKeys.audioPrefix,
      NoteKeys.audioAdded,
    );
    final attachmentTexts = _texts(fields, NoteKeys.fileTextPrefix);
    final attachments = [
      for (final MapEntry(:key, :value) in fields.entries)
        if (key.startsWith(NoteKeys.filePrefix) && value != null)
          Attachment.read(key.substring(NoteKeys.filePrefix.length), value),
    ];
    final gone = [
      for (final hash in _blobs(fields, NoteKeys.filePrefix, null))
        if (_hasText(attachmentTexts[hash])) hash,
    ];
    final removedPhotos = [
      for (final hash in _blobs(fields, NoteKeys.photoPrefix, null))
        if (_hasText(photoTexts[hash])) hash,
    ];
    final removedRecordings = [
      for (final hash in _blobs(fields, NoteKeys.audioPrefix, null))
        if (_hasText(transcripts[hash])) hash,
    ];
    final listKind = parseListKind(fields[ChecklistKeys.kind])?.list;
    final ownTally = Tallies.holdsAField(fields);
    final ownPool = fields[SessionKeys.pool] != null;
    final boxes = _boxes(id, text, fields);
    // Only a Note that would be titled a Plain Note and shows no words is
    // looked up further (obf-1389): the sets the lookups ask are not kept
    // while another thread writes, and then they are worked out for each
    // Note asked. Whether it shows words is decided exactly, its name
    // worked out only where its text alone does not tell (obf-1395).
    final bare =
        !ownTally &&
        !ownPool &&
        photos.isEmpty &&
        removedPhotos.isEmpty &&
        recordings.isEmpty &&
        removedRecordings.isEmpty &&
        attachments.isEmpty &&
        gone.isEmpty &&
        !_titledLists.contains(listKind) &&
        !_showsWords(text, boxes);
    final tally = ownTally || (bare && _mergedTally(id));
    final session = ownPool || (bare && !tally && _leftSession(id, fields));
    return Note(
      id: id,
      text: text.text,
      textFormat: text.format,
      textVersion: text.version,
      textEditable: text.editable,
      codeLanguage: switch (fields[NoteKeys.language]) {
        final l? when l.isNotEmpty => l,
        _ => null,
      },
      context: _context(captured, fields, pass),
      place: place != null && _isPlace(place, pass) ? place : null,
      importance:
          Importance.values.asNameMap()[fields[NoteKeys.importance]] ??
          Importance.normal,
      trashed: trashed == null ? null : DateTime.parse(trashed),
      mergedInto: _mergedInto(id, pass),
      spawned: fields[NoteKeys.spawned] != null,
      nudge: DateTime.tryParse(fields[NoteKeys.nudge] ?? '')?.toUtc(),
      // The fields come in the order they were first written.
      photos: photos,
      recordings: recordings,
      transcripts: transcripts,
      photoTexts: photoTexts,
      removedPhotos: removedPhotos,
      removedRecordings: removedRecordings,
      // Only while the file stays: of a file that is gone, nothing is
      // left once its text is removed (obf-1207).
      removedTranscripts: [
        for (final hash in recordings)
          if (_removedText(fields, NoteKeys.transcript(hash))) hash,
      ],
      removedPhotoTexts: [
        for (final hash in photos)
          if (_removedText(fields, NoteKeys.ocr(hash))) hash,
      ],
      attachments: attachments,
      attachmentTexts: attachmentTexts,
      removedAttachments: gone.isEmpty ? const [] : _asAttached(id, gone),
      removedAttachmentTexts: [
        for (final file in attachments)
          if (_removedText(fields, NoteKeys.fileText(file.hash))) file.hash,
      ],
      boxes: boxes,
      listKind: listKind,
      loginTexts:
          parseListKind(fields[ChecklistKeys.kind])?.list == LoginKeys.login
          ? [
              ?fields[LoginKeys.username],
              ...Logins.addressesOf(fields[LoginKeys.addresses]),
            ]
          : const [],
      personTexts: PersonNotes.searchTextsOf(fields),
      accountTexts: AccountNotes.searchTextsOf(fields),
      wordlessTally: tally,
      wordlessSession: session,
    );
  }

  /// Whether a Note merged into the Note [id] makes it a Tally, as
  /// [Tallies.isTally] reads one (obf-1389), without reading [Tallies],
  /// which reads Notes.
  bool _mergedTally(String id) => _kindHolders().mergedTallies.contains(id);

  /// Whether an older version left the setup of a Session on a Routine of
  /// the Note [id], whose current [fields] hold no pool, as
  /// [Sessions.setupOf] reads one (obf-1389): asked only when a Routine
  /// holding a pool names it (obf-1395), the only Notes
  /// [Sessions.setupOf] finds such a setup for.
  bool _leftSession(String id, Map<String, String?> fields) {
    if (fields.containsKey(SessionKeys.pool)) return false;
    if (!_kindHolders().sessionNotes.contains(id)) return false;
    return Sessions(store).isSessionNote(id);
  }

  /// The Notes a Tally merged into them makes Tallies, and the Notes that
  /// a Routine holding the pool of a Session names (obf-1389, obf-1395),
  /// kept until the log changes; worked out while another thread writes,
  /// it is not kept, so only a Note that shows no words asks it. Only a
  /// Note that holds a field of a Tally and was merged, and an entity
  /// that holds a pool, is read; the others are found by their fields'
  /// keys alone.
  ({Set<String> mergedTallies, Set<String> sessionNotes}) _kindHolders() =>
      store.workedOut((Notes, #kindHolders), () {
        final merged = {
          for (final (id, field) in store.fieldsWithPrefix(NoteKeys.merged))
            if (field == NoteKeys.merged) id,
        };
        final holders = {
          for (final (id, _) in store.fieldsWithPrefix(TallyKeys.fieldPrefix))
            if (merged.contains(id)) id,
        };
        final into = <String>{};
        if (holders.isNotEmpty) {
          for (final MapEntry(key: id, value: fields)
              in store.currentFieldsOf(holders).entries) {
            if (fields[NoteKeys.type] != NoteKeys.typeNote ||
                fields[NoteKeys.captured] == null ||
                !Tallies.holdsAField(fields)) {
              continue;
            }
            if (_mergedInto(id) case final target?) into.add(target);
          }
        }
        final pools = {
          for (final (id, field) in store.fieldsWithPrefix(SessionKeys.pool))
            if (field == SessionKeys.pool) id,
        };
        // As [Sessions.setupOf] finds a setup left on a Routine: by the
        // Note a Routine not in the trash that holds a pool names now.
        final named = <String>{};
        if (pools.isNotEmpty) {
          for (final fields in store.currentFieldsOf(pools).values) {
            final note = fields[RoutineKeys.note];
            if (note != null &&
                fields[RoutineKeys.type] == RoutineKeys.typeRoutine &&
                fields[RoutineKeys.trashed] == null &&
                fields[SessionKeys.pool] != null) {
              named.add(note);
            }
          }
        }
        return (mergedTallies: into, sessionNotes: named);
      });

  /// The removed files [hashes] of the Note [id] as they were attached:
  /// each by the value of its field that wins by latest wins among those
  /// that name the file.
  List<Attachment> _asAttached(String id, List<String> hashes) {
    final history = store.history(id);
    return [
      for (final hash in hashes)
        Attachment.read(hash, () {
          final field = NoteKeys.file(hash);
          Entry? held;
          for (final e in history) {
            if (e.field != field || e.value == null) continue;
            if (held == null || Store.latestWins(e, held) > 0) held = e;
          }
          return held?.value ?? '';
        }()),
    ];
  }

  /// The boxes of the stored [text] of [id] with the ticks that count
  /// (ADR 0035); none in a text this version may not change, nor in a
  /// code text (#213).
  List<ShownBox> _boxes(
    String id,
    StoredText text,
    Map<String, String?> fields,
  ) {
    if (!text.editable || text.format == TextFormats.code) return const [];
    final ticked = fields.keys.any((k) => k.startsWith(BoxKeys.prefix));
    final ticks = ticked ? Boxes(store).ticks(id) : const <String, BoxTick>{};
    return TextBoxes.shown(text.text, ticks).boxes;
  }

  /// The hashes of the fields under [prefix] whose value is [value], in
  /// the order they were first written.
  static List<String> _blobs(
    Map<String, String?> fields,
    String prefix,
    String? value,
  ) => [
    for (final MapEntry(:key, value: held) in fields.entries)
      if (key.startsWith(prefix) && held == value) key.substring(prefix.length),
  ];

  /// Whether the text [field] was written and then removed: it holds
  /// null.
  static bool _removedText(Map<String, String?> fields, String field) =>
      fields.containsKey(field) && fields[field] == null;

  /// The texts under [prefix], by the hash they belong to.
  static Map<String, String> _texts(
    Map<String, String?> fields,
    String prefix,
  ) => {
    for (final MapEntry(:key, :value) in fields.entries)
      if (key.startsWith(prefix) && value != null)
        key.substring(prefix.length): value,
  };

  /// Every Note neither in the trash nor merged, newest capture first.
  List<Note> all() {
    final pass = _Pass(store);
    final notes = [
      for (final id in pass.ever)
        if (pass.notes[id] case final held? when _listed(id, held, pass))
          ?_note(id, held, pass),
    ];
    notes.sort((a, b) => b.captured.compareTo(a.captured));
    return notes;
  }

  /// How many Notes are Unsorted: [unsorted]'s length, worked out from
  /// the fields alone, without making a Note (obf-1069).
  int unsortedCount() => _unsortedFields(_Pass(store)).length;

  /// Every Unsorted Note's id with its own Nudge time and its capture,
  /// what the Nudge is planned over ([Alarms.nudge]): worked out from the
  /// fields alone, as [unsortedCount], without making a Note (obf-1091).
  /// Read as [Note.nudgeAt] and [Note.captured] are.
  List<(String, NudgeAnchor)> nudgeAnchors() => [
    for (final (id, fields) in _unsortedFields(_Pass(store)))
      if (fields[NoteKeys.captured] case final captured?)
        (
          id,
          _anchor(
            DateTime.parse(captured),
            DateTime.tryParse(fields[NoteKeys.nudge] ?? '')?.toUtc(),
          ),
        ),
  ];

  static NudgeAnchor _anchor(DateTime captured, DateTime? nudge) => (
    due: (nudge ?? captured.add(defaultNudge)).toUtc(),
    captured: captured.toUtc(),
  );

  /// The ids and fields of every Unsorted Note [pass] read, in its order,
  /// told from the fields alone.
  List<(String, Map<String, String?>)> _unsortedFields(_Pass pass) => [
    for (final id in pass.ever)
      if (pass.notes[id] case final fields?)
        if (fields[NoteKeys.captured] != null &&
            fields[NoteKeys.spawned] == null &&
            !_filed(fields[NoteKeys.place], pass) &&
            _listed(id, fields, pass))
          (id, fields),
  ];

  /// Whether [place] is an Area or a Topic that exists, as [pass] read
  /// them.
  bool _filed(String? place, _Pass pass) =>
      place != null && pass.places.contains(place);

  /// Whether the Note [id] of [fields] is neither in the trash nor
  /// merged: told before it is made.
  bool _listed(String id, Map<String, String?> fields, _Pass pass) =>
      fields[NoteKeys.trashed] == null && _mergedInto(id, pass) == null;

  /// Whether [id] is an Area or a Topic that exists, as [pass] read them
  /// when given.
  bool _isPlace(String id, _Pass? pass) =>
      pass?.places.contains(id) ?? Places(store).isPlace(id);

  /// Every Unsorted Note, oldest capture first.
  List<Note> unsorted() => [
    for (final note in all().reversed)
      if (note.isUnsorted) note,
  ];

  /// The Notes filed in the Area or Topic [placeId], newest capture
  /// first; an Area holds its Topics' Notes too. Only those Notes are
  /// made, told from their fields first (obf-1162), not every Note of
  /// the store as [all] would.
  List<Note> inside(String placeId) {
    final ids = {
      placeId,
      for (final topic in Places(store).topics(placeId)) topic.id,
    };
    final pass = _Pass(store);
    final notes = [
      for (final id in pass.ever)
        if (pass.notes[id] case final held?
            when ids.contains(held[NoteKeys.place]) && _listed(id, held, pass))
          if (_note(id, held, pass) case final note?
              when ids.contains(note.place))
            note,
    ];
    notes.sort((a, b) => b.captured.compareTo(a.captured));
    return notes;
  }

  /// How many Notes [inside] lists for [placeId]: worked out from the
  /// fields alone, without making a Note (obf-1093), as [unsortedCount].
  int countInside(String placeId) {
    final pass = _Pass(store);
    final ids = {
      placeId,
      for (final topic in Places(store).topics(placeId)) topic.id,
    };
    var count = 0;
    for (final id in pass.ever) {
      if (pass.notes[id] case final fields?
          when fields[NoteKeys.captured] != null &&
              ids.contains(fields[NoteKeys.place]) &&
              _filed(fields[NoteKeys.place], pass) &&
              _listed(id, fields, pass)) {
        count++;
      }
    }
    return count;
  }

  /// The places some Note not in the trash names as its place, merged
  /// ones too, of any writer (obf-1250): those Grooming never offers as
  /// empty. Told from the fields of one pass, without making a Note.
  Set<String> placesHeld() => {
    for (final fields in _Pass(store).notes.values)
      if (fields[NoteKeys.captured] != null && fields[NoteKeys.trashed] == null)
        ?fields[NoteKeys.place],
  };

  /// The Note [id] ends up in at the end of its Merge chain, or null when
  /// it stands alone. A chain stops before a Note this Device does not
  /// hold. A loop, from Devices merging both ways before they synced,
  /// stops at its lowest id, so every Device keeps the same Note. With
  /// [pass], the chain is followed in the fields it read.
  String? _mergedInto(String id, [_Pass? pass]) {
    final chain = [id];
    while (true) {
      final next = pass == null
          ? store.current(chain.last, NoteKeys.merged)
          : pass.notes[chain.last]?[NoteKeys.merged];
      if (next == null ||
          !(pass?.notes.containsKey(next) ??
              store.current(next, NoteKeys.type) == NoteKeys.typeNote)) {
        break;
      }
      final loop = chain.indexOf(next);
      if (loop >= 0) {
        final kept = chain
            .sublist(loop)
            .reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
        return kept == id ? null : kept;
      }
      chain.add(next);
    }
    return chain.last == id ? null : chain.last;
  }

  /// The Section [id]; shown under [noteId] when given, for the Amends of
  /// a merged Note. Its current [fields] and its [history], when given,
  /// are not read again, nor what [pass] read. One in the trash is none,
  /// unless [trashedToo].
  Section? _section(
    String id, {
    String? noteId,
    Map<String, String?>? fields,
    List<Entry>? history,
    _Pass? pass,
    bool trashedToo = false,
  }) {
    fields ??= store.currentFields(id);
    if (fields[SectionKeys.type] != SectionKeys.typeSection) return null;
    // One in the trash shows nowhere but there (obf-1349).
    if (!trashedToo && fields[SectionKeys.trashed] != null) return null;
    final owner = fields[SectionKeys.note];
    final captured = fields[SectionKeys.captured];
    if (owner == null || captured == null) return null;
    final text = StoredText.read(fields[SectionKeys.text]);
    final edit = _lastEdit(id, history);
    return Section(
      id: id,
      noteId: noteId ?? owner,
      text: text.text,
      textFormat: text.format,
      textVersion: text.version,
      textEditable: text.editable,
      context: _context(captured, fields, pass),
      boxes: _boxes(id, text, fields),
      codeLanguage: switch (fields[SectionKeys.language]) {
        final l? when l.isNotEmpty => l,
        _ => null,
      },
      modified: edit?.at,
      editedBy: edit?.by,
    );
  }

  /// The Section [id] as it shows under its Note: an Amend, or a Note
  /// merged into another; null when there is none.
  Section? section(String id) {
    if (!id.startsWith('note:')) return _section(id);
    final note = byId(id);
    final into = note?.mergedInto;
    return note == null || into == null ? null : _merged(note, into);
  }

  /// The Capture Context from the stored capture time and the [fields]
  /// of a Note or Section, with the Named Place its location lies in:
  /// among those [pass] read, when given.
  CaptureContext _context(
    String captured,
    Map<String, String?> fields, [
    _Pass? pass,
  ]) {
    // Notes and Sections keep their Capture Context under the same keys.
    final at = Coordinates.decode(fields[NoteKeys.location]);
    final package = fields[NoteKeys.sourcePackage];
    return CaptureContext(
      captured: DateTime.parse(captured),
      location: at,
      namedPlace: at == null
          ? null
          : pass == null
          ? NamedPlaces(store).at(at)
          : namedPlaceAt(pass.named, at),
      sourceApp: package == null || package.isEmpty
          ? null
          : SourceApp(package, label: fields[NoteKeys.sourceLabel]),
      calendarEvents: _names(fields[NoteKeys.calendar]),
      bluetoothDevices: _names(fields[NoteKeys.bluetooth]),
    );
  }

  /// A stored JSON list of names; empty when absent or unreadable.
  static List<String> _names(String? json) {
    if (json == null) return const [];
    try {
      final decoded = jsonDecode(json);
      return decoded is List ? decoded.whereType<String>().toList() : const [];
    } on FormatException {
      return const [];
    }
  }

  void _requireNote(String id) {
    if (byId(id) == null) throw ArgumentError.value(id, 'noteId', 'not a Note');
  }

  static void _requireFormat(String format) {
    if (!TextFormats.known.contains(format)) {
      throw ArgumentError.value(format, 'format', 'not a format known here');
    }
  }

  /// [text] in [format] as it is saved: every bare ☐, ✅ and ❌ a box
  /// with an id of its own (ADR 0035).
  static String _boxed(String text, String format) =>
      TextBoxes.convert(text, format: format, newId: Store.newId);

  static String _text(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(text, 'text', 'must not be empty');
    }
    return trimmed;
  }
}

/// What a list of many Notes reads once rather than for each Note
/// (obf-1069): every Note's fields, its Merge chain followed in them;
/// which Areas and Topics exist; the Named Places, once a Note has a
/// location. The pass over every Note is kept until the log changes
/// ([Store.workedOut]), so the lists of one read share it.
class _Pass {
  final Store store;

  /// The entities whose `$type` was a Note's at some time, in the order
  /// [Store.entitiesOfType] keeps; in a pass over some Notes
  /// ([_Pass.of]), those asked for.
  final Set<String> ever;

  /// The fields of every Note, by id: those whose current `$type` is a
  /// Note's, as [Store.currentFieldsOfType] reads them; in a pass over
  /// some Notes, of those and of the Notes their Merge chains lead to.
  final Map<String, Map<String, String?>> notes;

  /// Every Area and Topic that exists ([Places.ids]).
  late final places = Places(store).ids();

  /// Every Named Place ([NamedPlaces.all]).
  late final named = NamedPlaces(store).all();

  factory _Pass(Store store) => store.workedOut(_Pass, () {
    final ever = store.everOfType(NoteKeys.typeNote);
    return _Pass._(store, ever, {
      for (final MapEntry(key: id, value: fields)
          in store.currentFieldsOf(ever).entries)
        if (fields[NoteKeys.type] == NoteKeys.typeNote) id: fields,
    });
  });

  /// The pass over the Notes of [ids] alone, [ever] in their order: the
  /// fields of those that are Notes, and of the Notes their Merge chains
  /// lead to, read a few hundred at a time; those in [known], the current
  /// fields of some entities already read, not again.
  factory _Pass.of(
    Store store,
    Iterable<String> ids,
    Map<String, Map<String, String?>> known,
  ) {
    final asked = ids.toSet();
    final notes = <String, Map<String, String?>>{};
    final seen = <String>{};
    var reading = asked;
    while (reading.isNotEmpty) {
      seen.addAll(reading);
      final read = Notes(store)
          .currentFieldsOf(reading.where((id) => !known.containsKey(id)));
      for (final id in reading) {
        final fields = read[id] ?? known[id];
        if (fields != null && fields[NoteKeys.type] == NoteKeys.typeNote) {
          notes[id] = fields;
        }
      }
      reading = {
        for (final id in reading)
          if (notes[id]?[NoteKeys.merged] case final next?)
            if (!seen.contains(next)) next,
      };
    }
    return _Pass._(store, asked, notes);
  }

  _Pass._(this.store, this.ever, this.notes);
}
