import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
import 'place_names.dart';
import 'run_over.dart';
import 'system_bars.dart';

/// The type of a vCard file handed to another app.
const vcardMimeType = 'text/x-vcard';

/// Picks people of the phone's contacts and makes a Person of each
/// (obf-1242): asks to read the contacts when not allowed yet, lists
/// them on a page of their own, reads those picked once and files them
/// into the Area for people ([addPeople]). Nothing stays linked.
Future<void> importPhoneContacts(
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
  await addPeople(navigator, announcements, t, store, trail, VCards.read(text));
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
/// app, or one picked. A file larger than [VCards.maxBytes] or one that
/// cannot be read is announced as failed.
Future<void> importVcards(
  NavigatorState navigator,
  Announcements? announcements,
  AppLocalizations t,
  Store store,
  BrowserTrail? trail,
  List<DeviceFile> files,
) async {
  final cards = <PersonCard>[];
  var skipped = 0;
  try {
    for (final file in files) {
      final read = File(file.path);
      if (read.lengthSync() > VCards.maxBytes) {
        throw FileSystemException('larger than the largest read', file.name);
      }
      final found = VCards.read(VCards.decode(read.readAsBytesSync()));
      cards.addAll(found.cards);
      skipped += found.skipped;
    }
  } on FileSystemException catch (e) {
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
  } finally {
    for (final file in files) {
      unawaited(dropPickedCopy(file.path));
    }
  }
  await addPeople(
    navigator,
    announcements,
    t,
    store,
    trail,
    VCardsRead(cards, skipped),
    name: files.length == 1 ? files.single.name : null,
  );
}

/// Files the cards of [read] into the Area for people as Persons
/// ([PersonCards.add]), making it as "People" in the app's language when
/// there is none, as a long job beside the app ([ImportJobs], after the
/// Import running now), so the app keeps drawing while thousands are
/// written and Abort on the page Running stops it. Then says at the top
/// that the Import finished, without values (UI laws): its tap shows how
/// many went where, with a way into the Area. With no card, it says that
/// nothing was found; where the writing failed, that it failed.
Future<void> addPeople(
  NavigatorState navigator,
  Announcements? announcements,
  AppLocalizations t,
  Store store,
  BrowserTrail? trail,
  VCardsRead read, {
  String? name,
}) async {
  if (read.cards.isEmpty) {
    announceFailureWith(
      announcements,
      navigator,
      t.peopleNothing,
      title: t.importNothingTitle,
      cause: t.peopleNothingCause,
      fix: t.peopleNothingFix,
      details: t.peopleSkipped(read.skipped),
    );
    return;
  }
  final work = peopleImport(read.cards, t.peopleAreaName);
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
  final area = switch (summary.areaId) {
    final id? => Places(store).areaById(id),
    null => null,
  };
  final shown = area == null ? '' : areaName(t, area);
  final details = [
    if (summary.stopped case final of?) t.jobsImportStopped(summary.notes, of),
    if (area != null) t.peopleAdded(summary.notes, shown),
    if (read.skipped > 0) t.peopleSkipped(read.skipped),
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

/// Making Persons of [cards] in the Area for people, made as [areaName]
/// when there is none (obf-1242), as a job for a [JobRunner]: it crosses
/// into an isolate holding only the cards and the name.
ImportWork peopleImport(List<PersonCard> cards, String areaName) =>
    (store, folders, progress, stop) async {
      final added = PersonCards(store)
          .add(cards, areaName, progress: progress, stop: stop);
      return ImportSummary(
        areaId: added.areaId,
        notes: added.persons.length,
        notText: 0,
        tooLarge: 0,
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
            child: Text(context.t.close),
          ),
          if (open != null)
            TextButton(
              key: const ValueKey('peopleOpenArea'),
              onPressed: () {
                Navigator.of(context).pop();
                open();
              },
              child: Text(context.t.importOpenArea),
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
              child: Text(t.selectAll),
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
                  child: Text(t.contactsImport(_picked.length)),
                ),
              ),
            ),
    );
  }
}
