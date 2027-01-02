import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_lock.dart';
import 'areas_screen.dart';
import 'big_screen.dart';
import 'browser.dart';
import 'bundle_platform.dart';
import 'contacts_platform.dart';
import 'failure_dialog.dart';
import 'file_platform.dart';
import 'folder_platform.dart';
import 'import_run.dart';
import 'l10n.dart';
import 'page_bar.dart';
import 'password_import.dart';
import 'pictograms.dart';
import 'place_names.dart';
import 'run_over.dart';
import 'system_bars.dart';
import 'tap_mark.dart';

/// The type of a vCard file handed to another app.
const vcardMimeType = 'text/x-vcard';

/// Whether [importPhoneContacts] runs: a second tap on Import contacts,
/// also one the system held back while the app was busy, starts no
/// second Import of the same contacts (obf-1268).
var _contactsImporting = false;

/// Picks people of the phone's contacts and makes a Person of each
/// (obf-1242): asks to read the contacts when not allowed yet, lists
/// them on a page of their own, reads those picked once and files them
/// into the Area for people ([addPeople]). Nothing stays linked. While
/// it runs, a second call does nothing (obf-1268).
Future<void> importPhoneContacts(
  BuildContext context,
  Store store,
  BrowserTrail trail,
) async {
  if (_contactsImporting) return;
  _contactsImporting = true;
  try {
    await _importPhoneContacts(context, store, trail);
  } finally {
    _contactsImporting = false;
  }
}

Future<void> _importPhoneContacts(
  BuildContext context,
  Store store,
  BrowserTrail trail,
) async {
  final t = context.t;
  final contacts = ContactsScope.of(context);
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  if (!await contacts.allowRead()) {
    announceFailureWith(
      announcements,
      navigator,
      t.contactsNotAllowed,
      title: t.importContacts,
      cause: t.contactsNotAllowedCause,
      fix: t.contactsNotAllowedFix,
      details: 'contacts: reading not allowed',
    );
    return;
  }
  final listed = await contacts.list();
  if (!navigator.mounted) return;
  final picked = await navigator.push(
    MaterialPageRoute<List<String>>(
      builder: (_) => ContactsPickScreen(contacts: listed),
    ),
  );
  if (picked == null || picked.isEmpty) return;
  final text = await contacts.read(picked);
  if (!navigator.mounted) return;
  // The text is read as vCards in the Import's isolate, not here: a
  // phone's pictures make it long work (obf-1266).
  await addPeople(navigator, announcements, t, store, trail, text: text);
}

/// Picks vCard files with the system's picker and makes a Person of
/// each of their cards (obf-1242, [addPeople]); the picker's copies are
/// deleted.
Future<void> importVcardFile(
  BuildContext context,
  Store store,
  BrowserTrail trail,
) async {
  final t = context.t;
  final files = FileScope.of(context);
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final picked = await files.pickFiles();
  if (picked.isEmpty || !navigator.mounted) return;
  await importVcards(navigator, announcements, t, store, trail, picked);
}

/// Makes Persons of the vCard files [files], copies the app holds, then
/// deletes the copies (obf-1242): those of a share from the contacts
/// app, or one picked. The files are read in the Import's isolate
/// (obf-1266); a file larger than [VCards.maxBytes] or one that cannot be
/// read is announced as failed.
Future<void> importVcards(
  NavigatorState navigator,
  Announcements? announcements,
  AppLocalizations t,
  Store store,
  BrowserTrail? trail,
  List<DeviceFile> files,
) async {
  try {
    await addPeople(
      navigator,
      announcements,
      t,
      store,
      trail,
      paths: [for (final file in files) file.path],
      name: files.length == 1 ? files.single.name : null,
    );
  } finally {
    for (final file in files) {
      unawaited(dropPickedCopy(file.path));
    }
  }
}

/// Counts the cards of a vCard file off the UI isolate, as one may hold
/// thousands with their pictures; tests count in place.
@visibleForTesting
Future<R> Function<R>(FutureOr<R> Function() work) cardsWork = Isolate.run;

/// The text of the vCard file [bytes] and how many cards it holds. On its
/// own, so what crosses into the isolate holds the bytes alone.
Future<({String text, int count})> _cardsOf(Uint8List bytes) => cardsWork(() {
  final text = VCards.decode(bytes);
  return (text: text, count: VCards.read(text).cards.length);
});

/// Makes Persons of the vCard file [bytes] named [name], attached to a
/// Note (obf-1405), after asking once with how many cards it holds; one
/// without any is only said at the top. Works on the bytes alone, so the
/// Attachment stays as it is, and goes on as every People Import does
/// ([addPeople]).
Future<void> importVcardBytes(
  BuildContext context,
  Store store,
  Uint8List bytes,
  String name,
) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final trail = BigScreen.scopeOf(context)?.trail;
  if (bytes.length > VCards.maxBytes) {
    announceFailureWith(
      announcements,
      navigator,
      t.vcardsFailed,
      title: t.importFailedTitle,
      cause: t.vcardsFailedCause,
      fix: t.vcardsFailedFix,
      details: 'vcard: larger than the largest read, ${bytes.length} bytes',
    );
    return;
  }
  final (:text, :count) = await _cardsOf(bytes);
  if (runOver(store) || !navigator.mounted) return;
  if (count == 0) {
    announcements?.announce(t.attachmentImportNoPeople);
    return;
  }
  final yes = await showDialog<bool>(
    context: navigator.context,
    builder: (context) => AlertDialog(
      title: Text(t.attachmentImportPeopleTitle),
      content: Text(t.attachmentImportPeople(count)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        FilledButton(
          key: const ValueKey('file-import-yes'),
          onPressed: () => Navigator.of(context).pop(true),
          child: ActionWords(
            Icons.file_download_outlined,
            Text(t.statementImport),
          ),
        ),
      ],
    ),
  );
  if (yes != true || runOver(store) || !navigator.mounted) return;
  // Long work, marked again at its end (UI laws).
  await TapMarks.track(
    navigator.context,
    addPeople(
      navigator,
      announcements,
      t,
      store,
      trail,
      text: text,
      name: name.isEmpty ? null : name,
    ),
  );
}

/// A vCard file a People Import could not read (obf-1266): larger than
/// [VCards.maxBytes], or failing to read.
class VCardsUnreadable implements Exception {
  final String message;

  const VCardsUnreadable(this.message);

  @override
  String toString() => message;
}

/// The cards of the vCard [text] and of the files at [paths], read where
/// the Import runs (obf-1266); throws [VCardsUnreadable] for a file
/// larger than [VCards.maxBytes] or one that cannot be read.
VCardsRead readPeople(String? text, List<String> paths) {
  final cards = <PersonCard>[];
  var skipped = 0;
  void take(VCardsRead read) {
    cards.addAll(read.cards);
    skipped += read.skipped;
  }

  if (text != null) take(VCards.read(text));
  for (final path in paths) {
    final Uint8List bytes;
    try {
      final file = File(path);
      if (file.lengthSync() > VCards.maxBytes) {
        throw VCardsUnreadable('larger than the largest read: $path');
      }
      bytes = file.readAsBytesSync();
    } on FileSystemException catch (e) {
      throw VCardsUnreadable(e.message);
    }
    take(VCards.read(VCards.decode(bytes)));
  }
  return VCardsRead(cards, skipped);
}

/// Files the cards of the vCard [text] and of the files at [paths] into
/// the Area for people as Persons ([PersonCards.add]), making it as
/// "People" in the app's language when there is none, as a long job
/// beside the app ([ImportJobs], after the Import running now): the
/// cards are read there too (obf-1266), so the app keeps drawing while
/// thousands are read and written, and Abort on the page Running stops
/// it. Then says at the top that the Import finished, without values (UI
/// laws): its tap shows how many went where and how many already there
/// got new values (obf-1270), with a way into the Area. With no card, it
/// says that nothing was found; where a file could not be read or the
/// writing failed, that it failed.
Future<void> addPeople(
  NavigatorState navigator,
  Announcements? announcements,
  AppLocalizations t,
  Store store,
  BrowserTrail? trail, {
  String? text,
  List<String> paths = const [],
  String? name,
}) async {
  final work = peopleImport(text, paths, t.peopleAreaName);
  final ImportSummary summary;
  try {
    if (ImportJobsScope.of(navigator.context) case final jobs?) {
      await _free(jobs);
      if (runOver(store)) return;
      summary = await jobs.run(ImportJob(ImportKind.people, name: name), work);
    } else {
      summary = await InlineJobRunner(FolderScope.of(navigator.context))
          .run(store, work, (_, _) {}, JobStop());
    }
  } on VCardsUnreadable catch (e) {
    if (runOver(store) || !navigator.mounted) return;
    announceFailureWith(
      announcements,
      navigator,
      t.vcardsFailed,
      title: t.importFailedTitle,
      cause: t.vcardsFailedCause,
      fix: t.vcardsFailedFix,
      details: 'vcard: ${e.message}',
    );
    return;
  } on Exception catch (e) {
    if (runOver(store) || !navigator.mounted) return;
    // The Persons made before it failed stay, as an Import's Notes do.
    announceFailureWith(
      announcements,
      navigator,
      t.peopleFailed,
      title: t.importFailedTitle,
      cause: t.peopleFailedCause,
      fix: t.peopleFailedFix,
      details: 'people: ${e.runtimeType}',
    );
    return;
  }
  // A Restart ended this run of the app meanwhile: nobody is left to
  // tell.
  if (runOver(store) || !navigator.mounted) return;
  final skipped = summary.notText;
  if (summary.areaId == null &&
      summary.notes == 0 &&
      summary.updated == 0 &&
      summary.stopped == null) {
    announceFailureWith(
      announcements,
      navigator,
      t.peopleNothing,
      title: t.importNothingTitle,
      cause: t.peopleNothingCause,
      fix: t.peopleNothingFix,
      details: t.peopleSkipped(skipped),
    );
    return;
  }
  final area = switch (summary.areaId) {
    final id? => Places(store).areaById(id),
    null => null,
  };
  final shown = area == null ? '' : areaName(t, area);
  final details = [
    if (summary.stopped case final of?) t.jobsImportStopped(summary.notes, of),
    if (area != null) t.peopleAdded(summary.notes, shown),
    if (summary.updated > 0) t.peopleUpdated(summary.updated),
    if (skipped > 0) t.peopleSkipped(skipped),
  ].join('\n');
  _announceDone(
    navigator,
    announcements,
    summary.stopped == null ? t.importFinished : t.jobsImportEnded,
    details,
    open: area == null || trail == null
        ? null
        : () => _openArea(navigator, store, trail, area),
  );
}

/// Reading the vCard [text] and the files at [paths] and making Persons
/// of their cards in the Area for people, made as [areaName] when there
/// is none (obf-1242), as a job for a [JobRunner]: it crosses into an
/// isolate holding only the text, the paths and the name, and reads the
/// cards there (obf-1266). The cards that named nobody come back as
/// [ImportSummary.notText], the Persons already there that got new
/// values as [ImportSummary.updated] (obf-1270).
ImportWork peopleImport(String? text, List<String> paths, String areaName) =>
    (store, folders, progress, stop) async {
      final read = readPeople(text, paths);
      final added = PersonCards(store)
          .add(read.cards, areaName, progress: progress, stop: stop);
      return ImportSummary(
        areaId: added.areaId,
        notes: added.persons.length,
        notText: read.skipped,
        tooLarge: 0,
        updated: added.updated.length,
        stopped: added.stopped,
      );
    };

/// Waits until no Import of [jobs] runs: one Import at a time.
Future<void> _free(ImportJobs jobs) async {
  while (jobs.running.value != null) {
    final free = Completer<void>();
    void heard() {
      if (jobs.running.value == null && !free.isCompleted) free.complete();
    }

    jobs.running.addListener(heard);
    try {
      await free.future;
    } finally {
      jobs.running.removeListener(heard);
    }
  }
}

/// Says [said] at the top, a job done, its tap showing [details] in a
/// dialog, with Open the Area when [open] is given.
void _announceDone(
  NavigatorState navigator,
  Announcements? announcements,
  String said,
  String details, {
  VoidCallback? open,
}) => announcements?.announce(
  said,
  onTap: () => unawaited(
    showDialog<void>(
      context: navigator.context,
      builder: (context) => AlertDialog(
        title: Text(said),
        content: SingleChildScrollView(child: Text(details)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: ActionWords(Icons.close, Text(context.t.close)),
          ),
          if (open != null)
            TextButton(
              key: const ValueKey('peopleOpenArea'),
              onPressed: () {
                Navigator.of(context).pop();
                open();
              },
              child: ActionWords(
                Icons.folder_outlined,
                Text(context.t.importOpenArea),
              ),
            ),
        ],
      ),
    ),
  ),
);

/// The Persons this Device shows (obf-1242): all of them, but those of
/// a locked Area that is closed now.
List<String> shownPersons(BuildContext context, Store store) {
  final lock = LockScope.of(context);
  final notes = Notes(store);
  final locks = AreaLocks(store);
  return [
    for (final id in PersonCards(store).persons())
      if (notes.byId(id) case final note?
          when !(lock?.isAreaClosed(locks.areaOf(note) ?? '') ?? false))
        id,
  ];
}

/// Writes the Persons [ids] into one vCard 3.0 file and offers it to
/// the app the user picks (obf-1242); with none, says so.
Future<void> exportVcards(
  BuildContext context,
  Store store,
  List<String> ids,
) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final files = BundleScope.of(context);
  final cards = PersonCards(store);
  final going = [for (final id in ids) ?cards.cardOf(id)];
  if (going.isEmpty) {
    announcements?.announce(t.vcardsNoPeople);
    return;
  }
  void notSent(String cause, String fix, String details) => announceFailureWith(
    announcements,
    navigator,
    t.vcardsNotSent,
    title: t.vcardsNotSent,
    cause: cause,
    fix: fix,
    details: details,
  );
  final path = await files.exportPath(vcardFileName);
  if (path == null) {
    notSent(t.vcardsNotSentCause, t.nothingLostFix, 'vcard: no path');
    return;
  }
  try {
    File(path).writeAsBytesSync(utf8.encode(VCards.write(going)));
  } on FileSystemException catch (e) {
    notSent(t.vcardsNotSentCause, t.nothingLostFix, 'vcard: ${e.message}');
    return;
  }
  if (await files.share(path, type: vcardMimeType) == ShareOutcome.noApp) {
    notSent(t.sendNoApp, t.sendNoAppFix, 'vcard: no app took the file');
  }
}

/// The name of an exported vCard file.
const vcardFileName = 'people.vcf';

/// Adds the Persons [ids] to the phone's contacts as new contacts
/// (obf-1242): asks to write the contacts when not allowed yet, then
/// says at the top that it is done, its tap how many were added. Each time anew: a contact added
/// before is not looked for.
Future<void> writeToPhone(
  BuildContext context,
  Store store,
  List<String> ids,
) async {
  final t = context.t;
  final contacts = ContactsScope.of(context);
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final cards = PersonCards(store);
  final going = [for (final id in ids) ?cards.cardOf(id)];
  if (going.isEmpty) {
    announcements?.announce(t.vcardsNoPeople);
    return;
  }
  if (!await contacts.allowWrite()) {
    announceFailureWith(
      announcements,
      navigator,
      t.contactsWriteNotAllowed,
      title: t.writeToPhone,
      cause: t.contactsNotAllowedCause,
      fix: t.contactsNotAllowedFix,
      details: 'contacts: writing not allowed',
    );
    return;
  }
  final written = await contacts.write(going);
  if (written == 0) {
    announceFailureWith(
      announcements,
      navigator,
      t.contactsWriteFailed,
      title: t.writeToPhone,
      cause: t.contactsWriteFailedCause,
      fix: t.nothingLostFix,
      details: 'contacts: none written of ${going.length}',
    );
    return;
  }
  _announceDone(
    navigator,
    announcements,
    t.contactsWrittenDone,
    t.contactsWritten(written),
  );
}

/// The notes browser on top, the Areas list and in it [area], as an
/// Import opens the Area it made; the Areas list alone while [area] is
/// locked and closed.
void _openArea(
  NavigatorState navigator,
  Store store,
  BrowserTrail trail,
  Area area,
) {
  final notes = Notes(store);
  final places = Places(store);
  trail.choseArea(area);
  unawaited(
    navigator.push(
      BrowserRoute<void>(
        place: const ShownPlace(PlaceKind.areas),
        builder: (_) => AreasScreen(notes: notes, places: places, trail: trail),
      ),
    ),
  );
  final closed =
      LockScope.of(navigator.context)?.isAreaClosed(area.id) ?? false;
  if (closed) return;
  unawaited(
    navigator.push(
      BrowserRoute<void>(
        place: ShownPlace.area(area.id),
        builder: (_) => AreaScreen(
          notes: notes,
          places: places,
          trail: trail,
          areaId: area.id,
        ),
      ),
    ),
  );
}

/// The page that picks contacts of the phone to import (obf-1242): each
/// a row with a checkbox, none ticked at first, Select all in the bar,
/// and Import with how many below; Back picks none.
class ContactsPickScreen extends StatefulWidget {
  final List<PhoneContact> contacts;

  const ContactsPickScreen({super.key, required this.contacts});

  @override
  State<ContactsPickScreen> createState() => _ContactsPickScreenState();
}

class _ContactsPickScreenState extends State<ContactsPickScreen> {
  final _picked = <String>{};

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final all = widget.contacts;
    return Scaffold(
      appBar: pageBar(
        context,
        title: t.importContacts,
        actions: [
          if (all.isNotEmpty)
            TextButton(
              key: const ValueKey('contacts-all'),
              onPressed: () => setState(() {
                if (_picked.length == all.length) {
                  _picked.clear();
                } else {
                  _picked.addAll([for (final c in all) c.id]);
                }
              }),
              child: ActionWords(Icons.select_all, Text(t.selectAll)),
            ),
        ],
      ),
      body: all.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(t.contactsNone, textAlign: TextAlign.center),
              ),
            )
          : ListView.builder(
              padding: clearOfSystemBars(context, EdgeInsets.zero),
              itemCount: all.length,
              itemBuilder: (context, i) {
                final contact = all[i];
                return CheckboxListTile(
                  key: ValueKey('contact-${contact.id}'),
                  value: _picked.contains(contact.id),
                  title: Text(
                    contact.name.isEmpty ? t.contactsNoName : contact.name,
                  ),
                  onChanged: (on) => setState(() {
                    if (on ?? false) {
                      _picked.add(contact.id);
                    } else {
                      _picked.remove(contact.id);
                    }
                  }),
                );
              },
            ),
      bottomNavigationBar: all.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  key: const ValueKey('contacts-import'),
                  onPressed: _picked.isEmpty
                      ? null
                      : () => Navigator.of(context).pop([
                          for (final c in all)
                            if (_picked.contains(c.id)) c.id,
                        ]),
                  child: ActionWords(
                    Icons.file_download_outlined,
                    Text(t.contactsImport(_picked.length)),
                  ),
                ),
              ),
            ),
    );
  }
}
