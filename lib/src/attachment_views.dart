import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'attachment_reader.dart';
import 'bundle_platform.dart';
import 'calendar_import_screen.dart' show importCalendarBytes;
import 'contacts_platform.dart' show isVcardFile;
import 'failure_dialog.dart';
import 'file_platform.dart';
import 'found_marks.dart';
import 'l10n.dart';
import 'menu_groups.dart';
import 'merge_into_screen.dart';
import 'note_editor_screen.dart' show openNote;
import 'pack_screen.dart' show packSizeText;
import 'pdf_viewer.dart';
import 'people_cards.dart' show importVcardBytes;
import 'pictograms.dart';
import 'spotlight.dart';
import 'tap_mark.dart';

/// Keeps the bytes of the file at [path] on this Device among the attached
/// [files] of the store ([Blobs.putFrom]), copied and hashed off the UI
/// isolate, as a file may be 256 MiB; gives the hash. Tests keep them in
/// place, where the file system's own futures do not run.
@visibleForTesting
Future<String> Function(Blobs files, String path) keepDeviceFile = (
  files,
  path,
) => Isolate.run(() => files.putFrom(path));

/// Writes [bytes] to [path] for another app to open; tests write in place.
@visibleForTesting
Future<void> Function(String path, Uint8List bytes) writeOpenedFile = (
  path,
  bytes,
) => File(path).writeAsBytes(bytes, flush: true);

/// The icon of a file of [kind] (#267): a PDF, a text document, a
/// table, plain text or Markdown, anything else.
IconData attachmentIcon(FileKind kind) => switch (kind) {
  FileKind.pdf => Icons.picture_as_pdf_outlined,
  FileKind.docx || FileKind.odt => Icons.description_outlined,
  FileKind.xlsx || FileKind.ods => Icons.grid_on_outlined,
  FileKind.text => Icons.article_outlined,
  FileKind.other => Icons.insert_drive_file_outlined,
};

/// What a file's row says under its name: its size, and its pages when
/// they were counted.
String attachmentFacts(BuildContext context, Attachment file) {
  final locale = Localizations.localeOf(context).toString();
  return [
    packSizeText(locale, file.size),
    if (file.pages case final pages?) context.t.attachmentPages(pages),
  ].join(' · ');
}

/// The words a Note made from a file alone goes by where only its words
/// fit, as in a row or an alarm (#267): the file's name, else the word
/// for a file.
String aloneFileTitle(BuildContext context, Attachment file) =>
    file.name.isEmpty ? context.t.attachment : file.name;

/// An Attachment of a Note (#267, ADR 0047): the icon of its kind, its
/// name and size; a tap opens it ([openAttachment]), a PDF full screen
/// (#286). Its ⋮, and a long press on it, open its menu
/// ([attachmentMenu], obf-1401).
/// [large] draws the name as a card's title, for a Note made from the
/// file alone. [noteId] names the Note that holds it, so the question
/// before an app opens says who added it; null for a file held for a
/// Note not saved yet, which has no menu. [onLeft] runs once its menu took
/// it off that Note (obf-1404), for a page that does not follow the log.
class AttachmentRow extends StatelessWidget {
  final Attachment file;
  final bool large;
  final String? noteId;
  final VoidCallback? onLeft;

  const AttachmentRow({
    super.key,
    required this.file,
    this.large = false,
    this.noteId,
    this.onLeft,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final name = aloneFileTitle(context, file);
    final notes = AttachmentScope.of(context);
    final noteId = this.noteId;
    final open = notes == null
        ? null
        : () => unawaited(openAttachment(context, notes, file, noteId: noteId));
    // A node of its own, as the ⋮ beside it is one.
    Widget row(Widget child) => Semantics(
      container: true,
      button: notes != null,
      label: t.openFile(name),
      onTap: open,
      excludeSemantics: true,
      child: child,
    );
    final ink = InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Icon(
                attachmentIcon(file.kind),
                size: large ? 36 : 28,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // The places a search or the find bar found in its
                    // name (obf-1047), where it shows as it is.
                    foundText(
                      context,
                      name,
                      name == file.name
                          ? FindScope.ofKey(
                              context,
                              FindingPart.fileName,
                              file.hash,
                            )
                          : null,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: large
                          ? theme.textTheme.titleMedium
                          : theme.textTheme.bodyLarge,
                    ),
                    Text(
                      attachmentFacts(context, file),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (notes == null || noteId == null) return row(ink);
    return Row(
      children: [
        Expanded(
          // A Note of one file alone is that file as its card: there a
          // long press stays the card's, which opens the editor.
          child: row(
            large
                ? ink
                : GestureDetector(
                    onLongPressStart: (details) => unawaited(
                      _openMenu(context, notes, noteId, details.globalPosition),
                    ),
                    child: ink,
                  ),
          ),
        ),
        // Its tip shows once, on one row, however many there are.
        Spotlight(
          id: 'attachment-menu',
          child: Builder(
            builder: (button) => IconButton(
              key: ValueKey('file-menu:${file.hash}'),
              tooltip: t.attachmentMenu(name),
              icon: ActionIcon(Icon(Icons.more_vert), t.more),
              onPressed: () {
                final box = button.findRenderObject() as RenderBox?;
                if (box == null) return;
                unawaited(
                  _openMenu(
                    button,
                    notes,
                    noteId,
                    box.localToGlobal(box.size.center(Offset.zero)),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// Opens the file's menu at [at] (global) and does what is picked.
  Future<void> _openMenu(
    BuildContext context,
    Notes notes,
    String noteId,
    Offset at,
  ) async {
    final picked = await showMenuAt(
      context,
      at,
      attachmentMenu(context, notes, file, noteId, onLeft: onLeft),
    );
    if (picked == null || !context.mounted) return;
    picked();
  }
}

/// What can be done with [file] of the Note [noteId] (obf-1401), each
/// entry doing what it says when picked: Open, as a tap on its row does,
/// Share to an app, Read text now for a file left to a computer that this
/// phone may read ([AttachmentReader.mayReadNow], obf-1403), Import… for
/// one an importer takes ([attachmentImportOf], obf-1405), and, where the
/// file may leave its Note, Move to another Note… and Make a Note of
/// it (obf-1404), [onLeft] running once it did. Only the first two in a
/// Legacy space, whose store is not the reader's. [context] is where the
/// menu opens from.
List<PopupMenuEntry<VoidCallback>> attachmentMenu(
  BuildContext context,
  Notes notes,
  Attachment file,
  String noteId, {
  VoidCallback? onLeft,
}) {
  final t = context.t;
  final reader = AttachmentReaderScope.of(context);
  final own = reader != null && identical(reader.notes.store, notes.store);
  PopupMenuItem<VoidCallback> item(
    String key,
    IconData icon,
    String label,
    VoidCallback run,
  ) => PopupMenuItem(
    key: ValueKey(key),
    value: run,
    child: ActionRow(icon: Icon(icon), words: Text(label)),
  );
  return cappedMenu(context, [
    item(
      'file-open',
      Icons.open_in_new,
      t.attachmentOpen,
      () => unawaited(openAttachment(context, notes, file, noteId: noteId)),
    ),
    item(
      'file-share',
      Icons.share_outlined,
      t.shareToApp,
      () => unawaited(shareAttachment(context, notes, file)),
    ),
    if (own && reader.mayReadNow(noteId, file.hash))
      item(
        'file-read-now',
        Icons.document_scanner_outlined,
        t.attachmentReadNow,
        () => unawaited(readAttachmentNow(context, noteId, file.hash)),
      ),
    if (own &&
        _mayImport(notes, noteId, file) &&
        notes.store.hasFile(file.hash))
      item(
        'file-import',
        Icons.file_download_outlined,
        t.attachmentImport,
        () => unawaited(importAttachment(context, notes, file, noteId)),
      ),
    if (own && _mayLeave(notes, noteId, file.hash)) ...[
      item(
        'file-move',
        Icons.drive_file_move_outline,
        t.attachmentMoveTo,
        () => unawaited(
          moveAttachmentTo(context, notes, file, noteId, onLeft: onLeft),
        ),
      ),
      item(
        'file-make-note',
        Icons.note_add_outlined,
        t.attachmentMakeNote,
        () =>
            makeNoteOfAttachment(context, notes, file, noteId, onLeft: onLeft),
      ),
    ],
  ]);
}

/// What an attached file can be imported as.
enum AttachmentImport {
  /// Persons, of a contact file (obf-1405).
  people,

  /// Reminders, of a calendar file (obf-1407).
  events,
}

/// What [file] can be imported as, by its name and type, or null: a
/// contact file by the test the vCard Import has ([isVcardFile]), a
/// calendar file by the core's ([CalendarFiles.isCalendarFile]).
AttachmentImport? attachmentImportOf(Attachment file) {
  final asPicked = DeviceFile(path: '', name: file.name, type: file.mediaType);
  if (isVcardFile(asPicked)) return AttachmentImport.people;
  if (CalendarFiles.isCalendarFile(file.name, file.mediaType)) {
    return AttachmentImport.events;
  }
  return null;
}

/// Whether [file] of the Note [noteId] can be imported here. Events go
/// where the Note lies, a merged one standing for the one it went into:
/// not from the trash, nor where this Device may make no Reminder.
bool _mayImport(Notes notes, String noteId, Attachment file) {
  switch (attachmentImportOf(file)) {
    case AttachmentImport.people:
      return true;
    case AttachmentImport.events:
      final note = notes.byId(noteId);
      final holder = switch (note?.mergedInto) {
        final into? => notes.byId(into),
        null => note,
      };
      final store = notes.store;
      return holder != null &&
          !holder.isTrashed &&
          !(note?.isTrashed ?? true) &&
          store.mayManage(store.areaOf(holder.id));
    case null:
      return false;
  }
}

/// Import… (obf-1405, obf-1407): runs the Import that takes [file] of [notes] on
/// its bytes, after it asked; the Attachment stays on its Note [noteId].
Future<void> importAttachment(
  BuildContext context,
  Notes notes,
  Attachment file,
  String noteId,
) async {
  final bytes = notes.fileBytes(file.hash);
  // The menu offers it only while the bytes are here.
  if (bytes == null) return;
  switch (attachmentImportOf(file)) {
    case AttachmentImport.people:
      await importVcardBytes(context, notes.store, bytes, file.name);
    case AttachmentImport.events:
      await importCalendarBytes(context, notes.store, noteId, bytes);
    case null:
      return;
  }
}

/// Whether the file [hash] may leave the Note [noteId] here: it may be
/// removed, and neither the Note nor the one it is merged into is in the
/// trash.
bool _mayLeave(Notes notes, String noteId, String hash) {
  final note = notes.byId(noteId);
  if (note == null || note.isTrashed) return false;
  final into = note.mergedInto;
  if (into != null && (notes.byId(into)?.isTrashed ?? true)) return false;
  return notes.mayRemoveAttachment(noteId, hash);
}

/// Move to another Note… (obf-1404): the Note picked among every one that
/// may take [file] of the Note [noteId] ([Notes.mayMoveAttachment]) gets
/// it, and the top says so with Open. Nothing picked, nothing changes; a
/// move refused after all is announced.
Future<void> moveAttachmentTo(
  BuildContext context,
  Notes notes,
  Attachment file,
  String noteId, {
  VoidCallback? onLeft,
}) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context);
  final intoId = await navigator.push(
    MaterialPageRoute<String>(
      builder: (_) => MergeIntoScreen(
        notes: notes,
        places: Places(notes.store),
        noteId: noteId,
        takes: (id) => notes.mayMoveAttachment(noteId, file.hash, id),
        title: t.attachmentMoveTo,
      ),
    ),
  );
  if (intoId == null) return;
  // Its title before the file is in it: one of files alone goes by them.
  final into = notes.byId(intoId);
  final title = into == null ? '' : noteText(t, into).split('\n').first.trim();
  try {
    notes.moveAttachment(noteId, file.hash, intoId);
  } on Object catch (e) {
    _announceNotMoved(t, announcements, navigator, 'move: $e');
    return;
  }
  onLeft?.call();
  announcements?.offer(
    t.attachmentMoved(title),
    t.splitOpen,
    () => _openById(navigator, notes, intoId),
  );
}

/// Make a Note of it (obf-1404): a new Note where the Note [noteId] lies
/// takes [file] ([Notes.noteOfAttachment]), and the top says so with Open,
/// as for a part split off. Refused, it is announced.
void makeNoteOfAttachment(
  BuildContext context,
  Notes notes,
  Attachment file,
  String noteId, {
  VoidCallback? onLeft,
}) {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context);
  final String made;
  try {
    made = notes.noteOfAttachment(noteId, file.hash);
  } on Object catch (e) {
    _announceNotMoved(t, announcements, navigator, 'make a Note: $e');
    return;
  }
  onLeft?.call();
  announcements?.offer(
    t.splitDone,
    t.splitOpen,
    () => _openById(navigator, notes, made),
  );
}

/// Opens the Note [id], unless it went meanwhile.
void _openById(NavigatorState navigator, Notes notes, String id) {
  final note = notes.byId(id);
  if (note == null || note.isTrashed || note.isMerged) return;
  if (!navigator.mounted) return;
  unawaited(openNote(navigator.context, notes, Places(notes.store), note));
}

void _announceNotMoved(
  AppLocalizations t,
  Announcements? announcements,
  NavigatorState navigator,
  String details,
) => announceFailureWith(
  announcements,
  navigator,
  t.attachmentNotMoved,
  title: t.attachmentNotMovedTitle,
  cause: t.attachmentNotMovedCause,
  fix: t.nothingLostFix,
  details: details,
);

/// Under [file], while a computer is to read it and has not
/// ([Attachment.computer]), [read] false: that its text follows from the
/// computer, dimmed, or, once the user asked for it here ([noteId] names
/// its Note, obf-1403), that it is being read; nothing otherwise. Its Attachment Text goes into the
/// Note's text (obf-1234), not under it.
class AttachmentTextLater extends StatelessWidget {
  final Attachment file;
  final String noteId;
  final bool read;

  const AttachmentTextLater({
    super.key,
    required this.file,
    required this.noteId,
    required this.read,
  });

  @override
  Widget build(BuildContext context) {
    if (read || !file.computer || !file.kind.hasText) {
      return const SizedBox.shrink();
    }
    final reader = AttachmentReaderScope.of(context);
    if (reader == null) return _line(context, reading: false);
    return ListenableBuilder(
      listenable: reader,
      // Read here meanwhile, also without any text found: no line.
      builder: (context, _) => reader.wasRead(noteId, file.hash)
          ? const SizedBox.shrink()
          : _line(context, reading: reader.readsNow(noteId, file.hash)),
    );
  }

  Widget _line(BuildContext context, {required bool reading}) {
    final t = context.t;
    final theme = Theme.of(context);
    final dimmed = theme.colorScheme.onSurfaceVariant;
    return Padding(
      key: ValueKey(
        '${reading ? 'file-reading' : 'file-text-later'}:${file.hash}',
      ),
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(
            reading ? Icons.hourglass_top_outlined : Icons.computer_outlined,
            size: 16,
            color: dimmed,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              reading ? t.attachmentReadingNow : t.attachmentTextFromComputer,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: dimmed,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Whether the file [hash] of [attachmentTexts] and
/// [removedAttachmentTexts], a Note's or a Section's, was read: its text
/// went into the text (obf-1234), or a version before kept it beside.
bool attachmentRead(
  Map<String, String> attachmentTexts,
  List<String> removedAttachmentTexts,
  String hash,
) => attachmentTexts.containsKey(hash) || removedAttachmentTexts.contains(hash);

/// Hands the [Notes] whose files the rows below open down to them; a row
/// without one only shows its file.
class AttachmentScope extends InheritedWidget {
  final Notes notes;

  const AttachmentScope({super.key, required this.notes, required super.child});

  static Notes? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AttachmentScope>()?.notes;

  @override
  bool updateShouldNotify(AttachmentScope oldWidget) =>
      notes != oldWidget.notes;
}

/// The media type Android installs an app from.
const apkMediaType = 'application/vnd.android.package-archive';

/// Whether [file] is an Android app, which the phone would offer to
/// install when it opens (#267): its name ends in `.apk`, `.apks`,
/// `.apkm` or `.xapk`, or its media type is that of an app.
bool mayInstall(Attachment file) {
  final name = file.name.trim().toLowerCase();
  const endings = ['.apk', '.apks', '.apkm', '.xapk'];
  return endings.any(name.endsWith) ||
      file.mediaType.trim().toLowerCase() == apkMediaType;
}

/// Opens [file] of [notes]: written where the app hands files to other
/// apps first, a PDF the system's renderer can draw full screen in the
/// app (#286), any other file with the
/// system's app for its type. On Android an app ([mayInstall]) asks
/// first, once, naming the file and, for the Note [noteId] another
/// person's Device added it to, that person. A file whose bytes are not
/// on this Device yet, or one no app opens, is announced at the top.
Future<void> openAttachment(
  BuildContext context,
  Notes notes,
  Attachment file, {
  String? noteId,
}) async {
  final t = context.t;
  if (defaultTargetPlatform == TargetPlatform.android && mayInstall(file)) {
    final by = noteId == null
        ? null
        : notes.store.fileAddedBy(noteId, file.hash)?.name;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.fileRiskTitle),
        content: Text(
          [
            t.fileRiskAppQuestion(file.name.isEmpty ? t.attachment : file.name),
            if (by != null && by.isNotEmpty) t.fileRiskAddedBy(by),
          ].join('\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: ActionWords(Icons.close, Text(t.cancel)),
          ),
          TextButton(
            key: const ValueKey('fileRiskOpen'),
            onPressed: () => Navigator.of(context).pop(true),
            child: ActionWords(Icons.open_in_new, Text(t.fileRiskOpen)),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
  }
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final pages = Navigator.of(context);
  final bundles = BundleScope.of(context);
  final files = FileScope.of(context);
  void failed(String cause, String fix, String details) => announceFailureWith(
    announcements,
    navigator,
    t.fileNotOpened,
    title: t.fileNotOpenedTitle,
    cause: cause,
    fix: fix,
    details: details,
  );
  final bytes = notes.fileBytes(file.hash);
  if (bytes == null) {
    return failed(
      t.fileNotHereCause,
      t.fileNotHereFix,
      'file ${file.hash}: its bytes are not on this Device yet',
    );
  }
  final path = await bundles.exportPath(
    file.name.isEmpty ? '${t.attachment}${attachmentEnding(file)}' : file.name,
  );
  if (path == null) {
    return failed(
      t.fileNoAppCause,
      t.fileNoAppFix,
      'file ${file.hash}: no path to write it to',
    );
  }
  try {
    await writeOpenedFile(path, bytes);
  } on FileSystemException catch (e) {
    return failed(t.fileNoAppCause, t.fileNoAppFix, 'file ${file.hash}: $e');
  }
  // A PDF the system cannot draw, as one locked with a password, opens
  // with its app as any other file.
  if (file.kind == FileKind.pdf) {
    final sizes = await files.pdfLayout(path);
    if (sizes != null && sizes.isNotEmpty) {
      await pages.push(
        MaterialPageRoute<void>(
          builder: (_) => PdfViewerScreen(file: file, path: path, pages: sizes),
        ),
      );
      return;
    }
  }
  if (!await files.open(path, file.mediaType)) {
    failed(
      t.fileNoAppCause,
      t.fileNoAppFix,
      'file ${file.hash}: no app took ${file.mediaType}',
    );
  }
}

/// The files picked or shared on this Device, kept as the core attaches
/// them, and those left out: each with its reason in [refused],
/// [tooLarge] when one was larger than a file may be.
typedef ReadFiles = ({
  List<NewFile> files,
  List<String> refused,
  bool tooLarge,
});

/// The files [picked] on this Device as the core attaches them (#267):
/// each kept among the attached files of [store] off the UI isolate
/// ([keepDeviceFile]), a PDF's pages counted where this Device has a
/// reader for them, so the core knows who reads its text (Q645). A file
/// larger than the most a file can be ([maxFileBytes]) or one that cannot
/// be read is left out ([announceNotAttached]); nothing of it is named in
/// the log. The copies on this Device go either way.
Future<ReadFiles> readPickedFiles(
  FilePlatform files,
  List<DeviceFile> picked,
  Store store,
) async {
  final kept = <NewFile>[];
  final refused = <String>[];
  var tooLarge = false;
  try {
    for (final file in picked) {
      final name = file.name.isEmpty ? file.path.split('/').last : file.name;
      try {
        final size = File(file.path).lengthSync();
        if (size > maxFileBytes) {
          tooLarge = true;
          refused.add('$name: $size bytes');
          continue;
        }
        final kind = FileTexts.kindOf(name, file.type);
        final pages = kind == FileKind.pdf
            ? await files.pdfPages(file.path)
            : null;
        final hash = await keepDeviceFile(store.blobs.files, file.path);
        kept.add(
          NewFile.kept(
            name: name,
            mediaType: file.type,
            hash: hash,
            size: size,
            pages: pages,
          ),
        );
      } on FileSystemException catch (e) {
        refused.add('$name: $e');
      }
    }
  } finally {
    dropDeviceFiles(picked);
  }
  return (files: kept, refused: refused, tooLarge: tooLarge);
}

/// Says at the top that files of [read] were left out, when any were;
/// its tap gives why.
void announceNotAttached(
  AppLocalizations t,
  Announcements? announcements,
  NavigatorState navigator,
  ReadFiles read,
) {
  if (read.refused.isEmpty) return;
  announceFailureWith(
    announcements,
    navigator,
    t.fileNotAttached,
    title: t.fileNotAttachedTitle,
    cause: read.tooLarge ? t.fileTooLargeCause : t.fileUnreadableCause,
    fix: t.fileNotAttachedFix,
    details: read.refused.join('\n'),
  );
}

/// Attaches [files] to the Note [noteId] of [notes]; how many it did. A
/// file the core refuses is left out.
int attachFiles(Notes notes, String noteId, List<NewFile> files) {
  var attached = 0;
  for (final file in files) {
    try {
      notes.attachFile(noteId, file);
      attached++;
    } on ArgumentError {
      // Larger than a file may be, or its kept bytes gone: both checked
      // as it was read in ([readPickedFiles]).
    }
  }
  return attached;
}

/// Reads the file [hash] of the Note [noteId] again, its Attachment Text
/// appended to the Note's text as one more block (ADR 0025, obf-1234); a
/// failure is announced at the top. Whether it did.
Future<bool> readAttachmentAgain(
  BuildContext context,
  String noteId,
  String hash,
) async {
  final reader = AttachmentReaderScope.of(context);
  if (reader == null) return false;
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final read = await reader.readAgain(noteId, hash);
  if (!read) {
    _announceNotRead(
      t,
      announcements,
      navigator,
      'read again: no Attachment Text for $hash',
    );
  }
  return read;
}

/// Reads the file [hash] of the Note [noteId], left to a computer, on
/// this phone (obf-1403), its text going into the Note's text; the line
/// under its row says so meanwhile ([AttachmentTextLater]). A file that
/// holds no text, or that could not be read, is announced at the top.
Future<void> readAttachmentNow(
  BuildContext context,
  String noteId,
  String hash,
) async {
  final reader = AttachmentReaderScope.of(context);
  if (reader == null) return;
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  // Its end marks the tap that began it once more (obf-1204).
  final tap = TapMarks.work(context);
  final reading = await reader.readNow(noteId, hash);
  tap.done(failed: reading == AttachmentReading.failed);
  switch (reading) {
    case AttachmentReading.taken:
      break;
    case AttachmentReading.empty:
      announcements?.announce(t.attachmentNoText);
    case AttachmentReading.failed:
      _announceNotRead(
        t,
        announcements,
        navigator,
        'read now: no Attachment Text for $hash',
      );
  }
}

void _announceNotRead(
  AppLocalizations t,
  Announcements? announcements,
  NavigatorState navigator,
  String details,
) => announceFailureWith(
  announcements,
  navigator,
  t.fileReadAgainFailed,
  title: t.fileReadAgainFailedTitle,
  cause: t.fileReadAgainCause,
  fix: t.generatedTextAgainFix,
  details: details,
);

/// Offers [file] of [notes] to the app the user picks (obf-1401), written
/// where the app hands files to other apps first. A share sheet left
/// without an app says nothing; a file whose bytes are not on this Device
/// yet, one that cannot be written, or one no app takes, is announced at
/// the top.
Future<void> shareAttachment(
  BuildContext context,
  Notes notes,
  Attachment file,
) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final bundles = BundleScope.of(context);
  void failed(String cause, String fix, String details) => announceFailureWith(
    announcements,
    navigator,
    t.attachmentNotShared,
    title: t.attachmentNotSharedTitle,
    cause: cause,
    fix: fix,
    details: details,
  );
  final bytes = notes.fileBytes(file.hash);
  if (bytes == null) {
    return failed(
      t.fileNotHereCause,
      t.fileNotHereFix,
      'file ${file.hash}: its bytes are not on this Device yet',
    );
  }
  final path = await bundles.exportPath(
    file.name.isEmpty ? '${t.attachment}${attachmentEnding(file)}' : file.name,
  );
  if (path == null) {
    return failed(
      t.attachmentNotWrittenCause,
      t.nothingLostFix,
      'file ${file.hash}: no path to write it to',
    );
  }
  try {
    await writeOpenedFile(path, bytes);
  } on FileSystemException catch (e) {
    return failed(
      t.attachmentNotWrittenCause,
      t.nothingLostFix,
      'file ${file.hash}: $e',
    );
  }
  if (await bundles.share(path, type: file.mediaType) == ShareOutcome.noApp) {
    failed(
      t.attachmentNoAppCause,
      t.shareNoAppFix,
      'file ${file.hash}: no app took ${file.mediaType}',
    );
  }
}

/// The ending, with its dot, of [file] by its kind, else its media type,
/// for one without a name, as the desktop names it; empty for a type not
/// known.
String attachmentEnding(Attachment file) {
  final ending = switch ((file.kind, file.mediaType)) {
    (FileKind.pdf, _) => 'pdf',
    (FileKind.docx, _) => 'docx',
    (FileKind.xlsx, _) => 'xlsx',
    (FileKind.odt, _) => 'odt',
    (FileKind.ods, _) => 'ods',
    (FileKind.text, 'text/markdown') => 'md',
    (FileKind.text, 'text/csv') => 'csv',
    (FileKind.text, 'text/tab-separated-values') => 'tsv',
    (FileKind.text, _) => 'txt',
    (_, 'image/jpeg') => 'jpg',
    (_, 'image/png') => 'png',
    (_, 'application/zip') => 'zip',
    (_, 'text/calendar') => 'ics',
    (_, 'text/vcard' || 'text/x-vcard' || 'text/directory') => 'vcf',
    _ => null,
  };
  return ending == null ? '' : '.$ending';
}
