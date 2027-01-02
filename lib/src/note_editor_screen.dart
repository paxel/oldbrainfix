import 'dates.dart';

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderEditable;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'account_note_view.dart';
import 'announcements.dart';
import 'app_links.dart' show LinkedFrom;
import 'app_lock.dart';
import 'area_look.dart';
import 'areas_screen.dart';
import 'attachment_views.dart';
import 'axt_export.dart';
import 'axt_nearby_screens.dart';
import 'bank_accounts_view.dart';
import 'big_screen.dart';
import 'box_ids.dart';
import 'capture_screen.dart' show insertAtCursor, pourIntoShopping;
import 'calendar_platform.dart';
import 'contacts_platform.dart';
import 'checklist_view.dart';
import 'code_languages_screen.dart';
import 'context_platform.dart';
import 'drafts.dart';
import 'edit_history.dart';
import 'failure_dialog.dart';
import 'favourites_view.dart';
import 'file_platform.dart';
import 'found_marks.dart';
import 'frogs_screen.dart';
import 'hidden_from_ai_view.dart';
import 'home_shortcuts.dart';
import 'l10n.dart';
import 'linked_from_reader.dart';
import 'line_editing.dart';
import 'location.dart';
import 'login_secrets.dart';
import 'login_view.dart';
import 'make_login_dialog.dart';
import 'look.dart';
import 'merge_into_screen.dart';
import 'note_card.dart';
import 'note_find.dart';
import 'note_history_screen.dart';
import 'occurrence_answers.dart';
import 'ocr_platform.dart';
import 'pack_screen.dart';
import 'page_bar.dart';
import 'page_turn.dart';
import 'people_cards.dart';
import 'person_note_view.dart';
import 'photo_platform.dart';
import 'photo_views.dart';
import 'pictograms.dart';
import 'place_names.dart';
import 'profile.dart' show profileDisplayName;
import 'parts_view.dart';
import 'relations_view.dart';
import 'routine_editor_screen.dart';
import 'schedule_text.dart';
import 'selection_toolbar.dart';
import 'sent_item_screen.dart';
import 'session_editor.dart';
import 'session_note.dart';
import 'setting_badges.dart';
import 'share_note.dart';
import 'shopping_list_view.dart';
import 'shopping_pick_screen.dart';
import 'sorting_unsorted.dart';
import 'speech_platform.dart';
import 'spotlight.dart';
import 'tap_mark.dart';
import 'text_images.dart';
import 'tally_entry_screen.dart';
import 'tally_field_screen.dart';
import 'table_screen.dart';
import 'tally_view.dart';
import 'text_marks_view.dart';
import 'text_pages_view.dart';
import 'two_row_text_field.dart';
import 'voice_platform.dart';
import 'voice_recorder.dart';

/// Opens the editor of [note]; returns once the user left it, or once it
/// moved on to the next of [sorting]. With [typeLines] the cursor starts
/// in the first, empty Line of a list just made (#161). With [find]
/// it opens with its find bar finding the search's words, at the place
/// the search found (obf-1047). [made] says the Note is being made
/// (obf-1072). With [typeText] the cursor starts in its text, the
/// keyboard up (obf-1140). On the big screen it opens as a dialog over
/// the list (obf-1148).
Future<void> openNote(
  BuildContext context,
  Notes notes,
  Places places,
  Note note, {
  bool typeLines = false,
  bool typeText = false,
  UnsortedShown? sorting,
  NoteFind? find,
  bool made = false,
}) => Navigator.of(context).push(
  noteRoute(
    context,
    (_) => NoteEditorScreen(
      notes: notes,
      places: places,
      drafts: DraftsScope.of(context),
      noteId: note.id,
      typeLines: typeLines,
      typeText: typeText,
      sorting: sorting,
      find: find,
      made: made,
    ),
  ),
);

/// What the calendar offers for [note], with [text] as typed in place
/// of its text: the Note on its own at a time the calendar app lets the
/// user pick, each event of its Routines and Reminders, and all of those
/// events as one calendar file when there are any. As for
/// [Note.calendarText], [text] goes from the first line with words after
/// the header of a block it starts with (obf-1234).
NoteCalendar noteCalendar(
  BuildContext context,
  Routines routines,
  Note note, {
  String text = '',
}) {
  final t = context.t;
  final typed = ExtractedText.unheaded(text).trim();
  final owned = routines.ofNote(note.id);
  final events = [
    for (final routine in owned) ...eventsOf(context, routines, routine),
  ];
  return (
    add: [
      (
        label: t.addNoteToCalendar,
        run: () => addToCalendar(
          context,
          CalendarEvent.ofText(
            note.id,
            typed.isEmpty ? noteCalendarText(t, note) : typed,
          ),
        ),
      ),
      for (final routine in owned) ...addChoices(context, routines, routine),
    ],
    file: events.isEmpty
        ? null
        : (
            label: t.shareCalendarFile,
            run: () => shareCalendarFile(context, routines.store, events),
          ),
  );
}

/// Asks for the text of a new Section of the Note [noteId] and adds it;
/// whether it did. The Section gets its own Capture Context when it
/// arrives, without asking; [attached] runs each time some did.
Future<bool> amendNote(
  BuildContext context,
  Notes notes,
  String noteId, {
  VoidCallback? attached,
}) async {
  final typed = await showDialog<({String text, bool markdown})>(
    context: context,
    builder: (_) => _AmendDialog(
      twoRows: notes.store.twoRowEditorOn,
      bar: notes.store.advanced,
    ),
  );
  final trimmed = typed?.text.trim();
  if (!context.mounted || typed == null || trimmed == null) return false;
  if (trimmed.isEmpty) return false;
  final section = notes.amend(
    noteId,
    trimmed,
    format: typed.markdown ? TextFormats.markdown : TextFormats.plain,
  );
  final here = currentIfGranted(LocationScope.of(context));
  final extras = currentExtras(notes.store, ContextScope.of(context));
  for (final attaching in [
    attachLocation(notes, section.id, here),
    attachExtras(notes, section.id, extras),
  ]) {
    unawaited(
      attaching.then((done) {
        if (done) attached?.call();
      }),
    );
  }
  return true;
}

/// Moves the Note [noteId] to the trash without asking and offers to
/// undo it at the top (#268); whether it went. Its Routines and Reminders
/// always go with it (#262), and the undo brings them back with it.
bool deleteNote(BuildContext context, Notes notes, String noteId) {
  final note = notes.byId(noteId);
  if (note == null || note.isTrashed || !notes.store.mayChange(noteId)) {
    return false;
  }
  final book = Routines(notes.store);
  book.trashNote(noteId);
  AnnouncementsScope.of(context)?.offerUndo(context.t.undoNoteTrashed, () {
    // The Trash, a purge or a sync may have got there first.
    if (notes.byId(noteId)?.isTrashed != true) return;
    if (!notes.store.mayChange(noteId)) return;
    book.restoreNote(noteId);
  });
  return true;
}

/// Removes the "From …" badge of the Note [noteId] (#164) without asking
/// and offers to undo it at the top (#268), which brings it back.
void removePackFrom(BuildContext context, Store store, String noteId) {
  if (store.packFrom(noteId) == null || !store.mayChange(noteId)) return;
  store.removePackFrom(noteId);
  AnnouncementsScope.of(context)?.offerUndo(context.t.undoPackFromRemoved, () {
    if (store.packFrom(noteId) != null || !store.mayChange(noteId)) return;
    store.restorePackFrom(noteId);
  });
}

/// Asks once whether the photo ([photo]) or voice recording [hash] of
/// the Note or Section [noteId] goes, with the verb on the button in the
/// error colour, and removes it; whether it did. Only the file goes: the
/// text read out of it stays in the text there (obf-1234).
Future<bool> removeMedia(
  BuildContext context,
  Notes notes,
  String noteId,
  String hash, {
  required bool photo,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => _RemoveDialog(
      title: photo
          ? context.t.removePhotoQuestion
          : context.t.removeRecordingQuestion,
      detail: photo
          ? context.t.removeAttachmentDetail
          : context.t.removeRecordingDetail,
    ),
  );
  // A sync while the dialog was open may have taken it already.
  final allowed = photo
      ? notes.mayRemovePhoto(noteId, hash)
      : notes.mayRemoveRecording(noteId, hash);
  if (confirmed != true || !allowed) return false;
  if (photo) {
    notes.removePhoto(noteId, hash);
  } else {
    notes.removeRecording(noteId, hash);
  }
  return true;
}

/// Asks once whether the Attachment [hash] of the Note or Section
/// [noteId] goes, the text read out of it staying in the text there
/// (ADR 0020, #267, obf-1234), and removes it; whether it did.
Future<bool> removeAttachment(
  BuildContext context,
  Notes notes,
  String noteId,
  String hash,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => _RemoveDialog(
      title: context.t.removeFileQuestion,
      detail: context.t.removeAttachmentDetail,
    ),
  );
  // A sync while the dialog was open may have taken it already.
  if (confirmed != true || !notes.mayRemoveAttachment(noteId, hash)) {
    return false;
  }
  notes.removeAttachment(noteId, hash);
  return true;
}

/// The photos, recordings and files of the Note [noteId] that this
/// Device may remove, for its card's ⋮ menu; a merged Note's Sections
/// are not on the card and are left to the editor.
List<MediaRemoval> mediaRemovals(
  BuildContext context,
  Notes notes,
  String noteId,
  void Function(Future<Object?> step) then,
) {
  final note = notes.byId(noteId);
  if (note == null) return const [];
  MediaRemoval removal(String hash, {required bool photo}) => (
    kind: photo ? RemovedMedia.photo : RemovedMedia.recording,
    hash: hash,
    text: '',
    run: () => then(removeMedia(context, notes, noteId, hash, photo: photo)),
  );
  return [
    for (final hash in note.photos)
      if (notes.mayRemovePhoto(noteId, hash)) removal(hash, photo: true),
    for (final hash in note.recordings)
      if (notes.mayRemoveRecording(noteId, hash)) removal(hash, photo: false),
    // Its files too (#267), named by the file, not its text.
    for (final file in note.attachments)
      if (notes.mayRemoveAttachment(noteId, file.hash))
        (
          kind: RemovedMedia.file,
          hash: file.hash,
          text: file.name,
          run: () => then(removeAttachment(context, notes, noteId, file.hash)),
        ),
  ];
}

/// The text of the Note [noteId] and of each of its Sections, oldest
/// first, as they show, the ids of their boxes left out, a blank line
/// between them, for "Copy text" (#183); a Checklist's or Shopping List's
/// Lines after its text as a task list (#323); a Login's fields as lines
/// after its name, its password and one-time code only with [secrets]
/// (obf-1200); a text that is empty is left out.
String noteCopyText(Notes notes, String noteId, {bool secrets = false}) {
  final note = notes.byId(noteId);
  if (note == null) return '';
  final lines = NoteShare.taskLines(notes.store, noteId, deviceWallClock);
  return [
    Logins(notes.store).exportText(noteId, secrets: secrets) ?? note.shownText,
    if (lines != null) NoteShare.taskList(lines),
    for (final section in notes.sections(noteId)) section.shownText,
  ].map((text) => text.trim()).where((text) => text.isNotEmpty).join('\n\n');
}

/// "Copy text" on the Note [noteId] ([noteCopyText]): a Login asks first
/// whether its password and one-time code go along (obf-1200), and
/// nothing is copied when the question is left without an answer.
Future<void> copyNoteText(
  BuildContext context,
  Notes notes,
  String noteId,
) async {
  final secrets = await askLoginSecrets(
    context,
    Logins(notes.store).holdsLogins([noteId]),
  );
  if (secrets == null) return;
  await Clipboard.setData(
    ClipboardData(text: noteCopyText(notes, noteId, secrets: secrets)),
  );
}

/// The ⋮ menu of [placed]'s card: [onEdit] opening the editor, and what
/// the Note editor offers beyond filing, scheduling and merging, as far
/// as this Device may (ADR 0013).
/// [changed] runs after each step that may have changed the Note.
/// A list of cards gives [advanced] and [packFrom] as it read them once
/// for all its cards (obf-1069); else they are read here.
NoteActions noteActions(
  BuildContext context,
  Notes notes,
  PlacedNote placed,
  VoidCallback changed, {
  VoidCallback? onEdit,
  bool? advanced,
  ({String id, String name})? Function()? packFrom,
}) {
  final id = placed.note.id;
  final from = packFrom != null ? packFrom() : notes.store.packFrom(id);
  final advancedOn = advanced ?? notes.store.advanced;
  void then(Future<Object?> step) => unawaited(
    step.then((_) {
      if (context.mounted) changed();
    }),
  );
  return NoteActions(
    advanced: advancedOn,
    onEdit: onEdit,
    onSend: () => unawaited(sendNoteFile(context, notes.store, id)),
    onShare: () => unawaited(shareNoteToApp(context, notes, id)),
    onExportPack: () => unawaited(exportPack(context, notes.store, id)),
    onExportAxt: () => unawaited(
      exportAxt(context, notes.store, [
        id,
      ], title: axtNoteTitle(notes.store, id)),
    ),
    onSendNearby: () => unawaited(sendToNearby(context, notes.store, [id])),
    packFrom: from == null ? null : profileDisplayName(context.t, from.name),
    onRemovePackFrom: from == null || !placed.changes
        ? null
        : () {
            removePackFrom(context, notes.store, id);
            changed();
          },
    // Copied says nothing: the text is on the screen (UI laws).
    onCopy: () => unawaited(copyNoteText(context, notes, id)),
    calendar: () => noteCalendar(context, Routines(notes.store), placed.note),
    onAmend: placed.amends
        ? () => then(
            amendNote(
              context,
              notes,
              id,
              attached: () {
                if (context.mounted) changed();
              },
            ),
          )
        : null,
    removals: placed.changes
        ? () => mediaRemovals(context, notes, id, then)
        : null,
    isTally: () => Tallies(notes.store).isTally(id),
    // Only a Note in the lists becomes a Tally (ADR 0028), and no Code
    // text (#213); only in Advanced (#197).
    onMakeTally:
        advancedOn &&
            placed.changes &&
            !placed.note.isTrashed &&
            !placed.note.isMerged &&
            placed.note.textFormat != TextFormats.code
        ? () => then(makeTally(context, notes, id))
        : null,
    onAddEntry: placed.amends
        ? () => then(addTallyEntry(context, notes, id))
        : null,
    // Where the phone can have one, for a Tally entries may be added to
    // (#284).
    onAddToHome:
        placed.amends &&
            !placed.note.isTrashed &&
            HomeShortcutsScope.of(context).available
        ? () => unawaited(addTallyToHome(context, notes, id))
        : null,
    checklist: () {
      final lists = Checklists(notes.store);
      final shopping = ShoppingLists(notes.store);
      // As the card shows it: for the Occurrence it is on (#121).
      final list = lists.shownNow(id, deviceWallClock);
      final shops = shopping.isShoppingList(id);
      void run(bool Function(Notes notes, String id) step) {
        if (step(notes, id)) changed();
      }

      return (
        // A Login becomes no Tally either (obf-1195), nor a Person
        // (obf-1241) or an Account (obf-1245).
        isList:
            list != null ||
            shops ||
            Logins(notes.store).isLogin(id) ||
            PersonNotes(notes.store).isPerson(id) ||
            AccountNotes(notes.store).isAccount(id),
        make: lists.mayMake(id) ? () => run(makeChecklist) : null,
        makeShopping: shopping.mayMake(id) ? () => run(makeShoppingList) : null,
        toPlain:
            (list != null || shops) &&
                placed.changes &&
                placed.note.textEditable
            ? () => run(shops ? shoppingListToPlain : checklistToPlain)
            : null,
        uncheckAll:
            list != null && list.checkedCount > 0 && mayCheckShown(lists, list)
            ? () {
                lists.uncheckAll(id, on: list.on);
                changed();
              }
            : null,
        onAgenda:
            checklistOnAgendaEntry(lists, id, changed) ??
            shoppingOnAgendaEntry(shopping, id, changed),
      );
    },
    showTicks: () => showTicksEntry(notes, id, changed),
    hideFromAi: () => hiddenFromAiEntry(notes.store, id, changed),
    star: () => starEntry(notes.store, id, changed),
    onDelete: placed.changes
        ? () {
            if (deleteNote(context, notes, id)) changed();
          }
        : null,
  );
}

/// How the boxes of [placed]'s card and of its Sections are ticked (ADR
/// 0035): wherever this Device holds a role, also on another person's
/// Note in a Shared Area and in a Section, as long as the Note is not in
/// the trash; each box says who ticked it last while the Note shows its
/// ticks on this Device. A tick is no edit of the text. [changed] runs
/// after a tick.
BoxTicking Function(String entity, List<ShownBox> boxes) boxTicks(
  Notes notes,
  PlacedNote placed,
  VoidCallback changed,
) {
  final store = notes.store;
  final shows = showsTicks(store, placed.note.id);
  final trashed = placed.note.isTrashed;
  return (entity, boxes) => BoxTicking(
    notes: notes,
    entity: entity,
    ticks: {for (final box in boxes) box.id: ?box.last},
    mayTick: !trashed && store.mayWriteIn(entity),
    showTicks: shows,
    changed: changed,
  );
}

/// The "Show on the Agenda" choice of the Checklist [noteId] (#143,
/// #219): how it shows on this person's Agenda, and choosing another way;
/// null unless it is a Checklist without a Routine. It is offered while
/// no Line is open too, for when Lines open again. [changed] runs after
/// a choice.
ListOnAgendaChoice? checklistOnAgendaEntry(
  Checklists lists,
  String noteId,
  VoidCallback changed,
) {
  if (!lists.mayShowOnAgenda(noteId)) return null;
  return (
    shows: lists.onAgenda(noteId),
    choose: (shows) {
      lists.setOnAgenda(noteId, shows);
      changed();
    },
  );
}

/// The "Show on the Agenda" choice of the Shopping List [noteId] (#186):
/// how it shows on this person's Agenda, and choosing another way; null
/// unless it is a Shopping List not in the trash nor merged. It is
/// offered while no Line is open too, for when Lines come back.
/// [changed] runs after a choice.
ListOnAgendaChoice? shoppingOnAgendaEntry(
  ShoppingLists lists,
  String noteId,
  VoidCallback changed,
) {
  if (!lists.mayShowOnAgenda(noteId)) return null;
  return (
    shows: lists.onAgenda(noteId),
    choose: (shows) {
      lists.setOnAgenda(noteId, shows);
      changed();
    },
  );
}

/// The Show ticks entry of the menu of the Note [noteId] (ADR 0035): on
/// or off, and switching it on this Device; null while neither the Note
/// nor a Section of it has a box. [changed] runs after a switch.
({bool on, VoidCallback toggle})? showTicksEntry(
  Notes notes,
  String noteId,
  VoidCallback changed,
) {
  final note = notes.byId(noteId);
  if (note == null) return null;
  if (note.boxes.isEmpty &&
      notes.sections(noteId).every((section) => section.boxes.isEmpty)) {
    return null;
  }
  final on = showsTicks(notes.store, noteId);
  return (
    on: on,
    toggle: () {
      setShowsTicks(notes.store, noteId, !on);
      changed();
    },
  );
}

/// What the full-screen view of a table of [placed]'s card writes (ADR
/// 0033): the Note's text after each change, as an edit of the text;
/// null where this Device may not change it, so the table is only read
/// there. A change that leaves no text keeps the old one, as the editor
/// does. [changed] runs after the edit.
TableEditing? tableEdit(Notes notes, PlacedNote placed, VoidCallback changed) {
  if (!placed.changes || !placed.note.textEditable) return null;
  final id = placed.note.id;
  return TableEditing(
    twoRows: notes.store.twoRowEditorOn,
    write: (change) {
      // A sync while it was open may have changed what may be written.
      final note = notes.byId(id);
      if (note == null ||
          !note.textEditable ||
          !notes.store.mayChange(id) ||
          note.isTrashed ||
          change.text.trim().isEmpty) {
        return null;
      }
      notes.edit(id, change.text);
      changed();
      // As kept: its new boxes have their ids (ADR 0035).
      return notes.byId(id)?.text;
    },
  );
}

/// Everything about one Note: its text, fixed in place and saved on
/// leaving, its photos at full width, each opening full screen when
/// tapped and with its Photo Text under it, a play button per voice
/// recording with its Transcript under it, the texts of the photos and
/// recordings removed while their texts stay, a row of badges under the
/// text for its settings (#160), its Importance, where it is filed, its
/// Capture Context, its Routines and Reminders, its kind, Show on the
/// Agenda and Show ticks, each opening its small editor, and its
/// Sections, each with its own Capture Context. A Section this Device may
/// edit, while the Note is not in the trash, is edited in a field of its
/// own as the Note's text is and saved with it; the others are only read,
/// their text selected and copied with a long press (#183). Under the
/// text its badges stand under the heading This Note, and at the page's
/// end its actions under Add, Share and Tidy, the groups of the desktop's
/// Note dialog (obf-1073); the bar keeps Undo, Redo, Find, the calendar,
/// History and Revert. "Add a
/// part" among its actions opens the box that amends it, not on a Note
/// being made (obf-1072); the "+" badge spawns a Routine, Reminder, Frog or
/// Session from it, as the card's menu does; the calendar button adds it,
/// or its Routines and Reminders, to the calendar; the send button sends
/// it as a Sent Item; "merge into…" merges it into another Note; the
/// trash button deletes it. Photo, Voice, Gallery and Paste, where the
/// Device has them, take a photo, record on a page with the big stop
/// button ([recordInto]), pick pictures or read the clipboard into the
/// Note, as the quick note did before (#352); "Add to a Shopping List"
/// makes the lines of a plain Note the Lines of a list and the Note goes
/// (#124). A photo or recording with a text, of the
/// Note or a Section, has a button under it that removes it and keeps the
/// text (ADR 0020).
///
/// A Note of a kind (#188), a Checklist, Shopping List or Tally, shows its
/// text as its name, a heading, and its description under it, folded to
/// one line until a tap, "Add a description" while it has none; then the
/// kind's content in the same card (obf-1071), its Lines or its Tally, and the rest under it. Its kind badge changes the kind.
///
/// Under each Transcript and Photo Text, "Replace Note text" and "Append
/// to Note text" take it over into the text of its Note or Section, and
/// "Remove generated text" removes it while the file stays; "Transcribe
/// again" and "Read the text again" make it anew while the file is on
/// this Device, a removed one included (ADR 0025).
///
/// Typed text survives the app being killed: it goes to the log when the
/// app goes to the background, and a [Draft] of it is kept after every
/// [draftPause] of typing until it does. A draft newer than the Note's
/// text comes back into the field when the Note is opened again.
///
/// A text in a format this version does not know shows as it is stored,
/// read-only, with a note that a newer version of the app is needed to
/// change it (ADR 0018); nothing here writes it.
class NoteEditorScreen extends StatefulWidget {
  /// How long typing rests before the draft is written.
  static const draftPause = Duration(seconds: 1);

  final Notes notes;
  final Places places;
  final Drafts drafts;
  final String noteId;

  /// Whether the cursor starts in the first, empty Line of a Checklist
  /// or Shopping List just made from the browser's "+" (#161).
  final bool typeLines;

  /// Whether the cursor starts in the Note's text, the keyboard up: a
  /// Note just made by the "+" of an Area or a Topic (obf-1140).
  final bool typeText;

  /// The Unsorted Notes of the list the Note was opened from (#313): once
  /// a step here sorts it, the editor shows the next of them, and the
  /// Agenda once none is left. Null where it was opened from anywhere
  /// else.
  final UnsortedShown? sorting;

  /// The words of a search to open the find bar with and the place to
  /// show (obf-1047); the find bar is closed when null.
  final NoteFind? find;

  /// Whether the Note is being made: opened from the quick note's Open in
  /// the editor, a list's "+" (obf-1072) or the "+" of an Area or a
  /// Topic (obf-1140). Such a Note has no "Add a
  /// part"; adding a part is for an existing Note, opened again.
  final bool made;

  const NoteEditorScreen({
    super.key,
    required this.notes,
    required this.places,
    required this.drafts,
    required this.noteId,
    this.typeLines = false,
    this.typeText = false,
    this.sorting,
    this.find,
    this.made = false,
  });

  @override
  State<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

/// The Note editor's groups on the bar at its bottom (obf-1073,
/// obf-1239), by name, in their order.
const editorGroups = ['this-note', 'add', 'share', 'tidy'];

/// The room under which the Note editor's bar of groups yields to the
/// text while the keyboard is open (obf-1239).
const shortRoom = 320.0;

/// The local setting that keeps which group of [editorGroups] is chosen
/// in the Note editor's tabs (obf-1239, obf-1286), its name; nothing
/// kept is all folded. This Device's alone, never synced.
const editorGroupOpenSetting = 'editorGroupOpen';

/// The local setting that kept the group [name] open before only one
/// stood open (obf-1239), 'true' then.
String _oldGroupOpenSetting(String name) => 'editorGroupOpen:$name';

/// The group of [editorGroups] chosen in the Note editor on [store]'s
/// Device (obf-1286): where only the settings of the groups each open
/// are kept, the first of them; none, all folded.
String? chosenEditorGroup(Store store) =>
    store.localSetting(editorGroupOpenSetting) ??
    editorGroups
        .where(
          (name) => store.localSetting(_oldGroupOpenSetting(name)) == 'true',
        )
        .firstOrNull;

/// One group of the Note editor's bar (obf-1239): its [name] of
/// [editorGroups], its heading and icon, the tips among its children
/// with whether each shows, and its children.
typedef _EditorGroup = ({
  String name,
  String heading,
  IconData icon,
  List<(String, bool)> spots,
  List<Widget> children,
});

/// The texts of the Note editor's fields: the Note's as typed, of a
/// Note of a kind its name and description joined, and each Section's
/// by its id.
typedef _Texts = ({String note, Map<String, String> sections});

/// The Relations of a Note as its editor reads them: every one but its
/// parts (obf-1237), its parts in their order and whether this Device
/// may order them (obf-1238).
typedef _ReadRelations = ({
  List<ShownRelation> related,
  List<ShownRelation> parts,
  bool orders,
});

class _NoteEditorScreenState extends State<NoteEditorScreen> {
  /// Lays the Note on its side with a button of its bar while it holds
  /// something wide (obf-1420).
  final _turn = PageTurn();

  /// Whether the text of the Note or of a Section holds a table or code, as
  /// it stands in the fields, and the texts that was last read from.
  bool _wide = false;
  List<(String, String)> _wideTexts = const [];

  /// Whether a text read out of a file of the Note holds one.
  bool _wideRead = false;

  /// Its tags are highlighted as they are typed (ADR 0032), a formatted
  /// text formatted, its marks shown in the bottom row (ADR 0033).
  late final _text = TagTextController(
    hideMarks: widget.notes.store.twoRowEditorOn,
  );
  late final _twoRows = widget.notes.store.twoRowEditorOn;

  /// The name of a Note of a kind (#188): the first line of its text,
  /// [_text] then holding its description, the rest. A line break typed
  /// or pasted into it moves what follows into the description.
  late final _name = TagTextController(hideMarks: _twoRows);

  /// Whether the fields hold the Note's text as a name and a description:
  /// for a Note of a kind, as it was when its text was put into them.
  var _named = false;

  /// Whether the description shows whole: while it is edited, or, where
  /// it is only read, once a tap unfolded it.
  var _descriptionOpen = false;
  final _descriptionFocus = FocusNode();
  late final AppLifecycleListener _lifecycle;
  Timer? _draftTimer;

  /// What is typed into the Lines of a Checklist or Shopping List (#141).
  final _lines = TypedLines();
  PlacedNote? _placed;
  List<Section> _sections = const [];

  /// The Notes that link to this one (obf-1035), but a closed locked
  /// Area's, shown at its end.
  List<Note> _linkedFrom = const [];
  List<Routine> _routines = const [];

  /// What the Note asks to check off now (#215): of each of its Routines
  /// and Reminders this Device may check off, the Occurrence due, else
  /// the latest Missed one.
  List<OpenOccurrence> _open = const [];

  /// Those whose schedule a newer version of the app saved (ADR 0034).
  List<NewerRoutine> _newerRoutines = const [];

  /// The Frog its badge shows (#259): the open one, or one eaten today or
  /// yesterday; none in the trash.
  Frog? _frog;

  /// The photos and recordings, by the Note or Section they belong to,
  /// that this Device may remove, the text read out of them staying in
  /// the text there (obf-1234).
  Set<(String, String)> _removable = const {};

  /// The files of the Note and of its Sections, as for [_removable], this
  /// Device may remove, and whose texts it may read again (#267).
  Set<(String, String)> _fileRemovable = const {};
  Set<(String, String)> _fileReadable = const {};

  /// The photos and recordings, as for [_removable], whose texts this
  /// Device may read out again: their files are here, and the text they
  /// go into may take them.
  Set<(String, String)> _remakeable = const {};

  /// Those being made again now.
  final _remaking = <(String, String)>{};

  /// The captured details, by the Note or Section they belong to, that
  /// this Device may remove while the capture time stays (ADR 0037).
  Set<(String, CapturedDetail)> _capturedRemovable = const {};

  /// The fields of the Sections whose text this Device may edit (#183),
  /// by the Section's id, each holding its text as stored, the ids of its
  /// boxes in it, as [_text] holds the Note's.
  final _sectionTexts = <String, TagTextController>{};

  /// How the boxes of the Note's text and of each Section's, by its id,
  /// are ticked (ADR 0035), and whether any of them has one.
  BoxTicking? _ticking;
  Map<String, BoxTicking> _sectionTicking = const {};
  bool _hasBoxes = false;

  /// Whether the Note shows its ticks on this Device (ADR 0035).
  bool _showsTicks = false;

  /// The Note's own mark Hidden from AI, and switching it, while it is
  /// marked or may be (#267); and whether something else hides it, such
  /// as its Area.
  ({bool on, VoidCallback toggle})? _hiddenFromAi;
  bool _hiddenByOther = false;

  /// The Note's star, and switching it, while it is a Favourite or may
  /// become one (obf-1208).
  ({bool on, VoidCallback toggle})? _star;
  late final _routineBook = Routines(widget.notes.store);
  late final _frogs = Frogs(widget.notes.store);

  /// Whether this Device may Amend the Note: anywhere it holds a role.
  bool _amends = true;

  /// The kind of the Note (#188), and the kinds this Device may change
  /// it to.
  NoteKind _kind = NoteKind.plain;
  Set<NoteKind> _kinds = const {};

  /// Whether the Note's Kind ever merges ([Notes.kindMerges], obf-1236):
  /// else Tidy has no Merge into….
  bool _merges = true;

  /// The texts, by the id of the Note or a Section, whose toolbar above
  /// marked text offers Split to own Note (obf-1236).
  Set<String> _splits = const {};

  /// Whether Add offers Relate to… (obf-1237): this Device may change
  /// the Note, in the lists, with room for one more Relation.
  bool _relates = false;

  /// The Relations of the Note shown at its end (obf-1237), but those to
  /// a closed locked Area's Notes and its parts.
  List<ShownRelation> _relations = const [];

  /// The Notes holding those of [_relations] this Device may remove and
  /// change (obf-1352).
  Set<String> _relationsRemovable = const {};

  /// The Tallies at the other end of [_relations] this Device may add an
  /// entry to (obf-1352).
  Set<String> _relationsAddEntry = const {};

  /// The parts of the Note shown below it as one document (obf-1238), in
  /// their order, but those of a closed locked Area.
  List<ShownRelation> _parts = const [];

  /// The parts this Device may take out of the document.
  Set<String> _partsRemovable = const {};

  /// Whether this Device may order the parts.
  bool _ordersParts = false;

  /// Whether a paste that looks like code waits for "Keep as code"
  /// under the text (#213), until it is taken or closed.
  bool _offersCode = false;

  /// What was pasted when [_offersCode] was offered: its first line may
  /// name its language (obf-1036).
  String _pastedCode = '';

  /// Whether "Show as formatted text" stands under the text (obf-1235):
  /// while a Plain Note's text this Device may change is plain and a
  /// block read out into it uses a format ([ExtractedText.offersFormatting]).
  final _offersFormatting = ValueNotifier(false);

  /// A Session Note's setup (#191), and its pool and count as its page
  /// edits them; null for any other Note.
  SessionSetup? _setup;
  SessionDraft? _sessionDraft;

  /// Whether this Device may change the Session's setup: as it may change
  /// the Note, in the lists (ADR 0039).
  bool _setsUp = false;

  /// How a Shopping List (#186) or a Checklist without a Routine (#219)
  /// shows on this person's Agenda; null for any other Note.
  ListOnAgendaChoice? _onAgenda;

  /// The reappear time a Shopping List's new Lines get and whether this
  /// Device may set it (obf-1358); null for any other Note.
  ({Reappear reappear, bool changes})? _newReappear;

  /// Whether the Shopping List has a Line this Device may change, for
  /// "Select Lines" (obf-1359).
  bool _selectsLines = false;

  /// The Lines ticked while "Select Lines" is on, null while it is off
  /// (obf-1359).
  final _selectingLines = ValueNotifier<Set<String>?>(null);

  /// Whether the last Paste found nothing to paste, said above the text
  /// until the user types or pastes again.
  final _pasteEmpty = ValueNotifier(false);

  /// The photos the text in the field places as images (obf-1183), as it
  /// is typed: they show in the text, not again beside it.
  final _placedPhotos = ValueNotifier<List<String>>(const []);

  /// The photos of each Section shown beside its text, by its id.
  var _sectionBeside = <String, List<String>>{};

  /// The App Lock, whose closed locked Areas keep their Shopping Lists
  /// out of Add to a Shopping List.
  AppLock? _lock;

  /// The Shopping Lists the Note's lines could go into (#124), read with
  /// the Note.
  List<Note> _toShopping = const [];

  /// The find bar (obf-1047): whether it shows, the words it finds, the
  /// places it found in the page's order and the one shown, and those
  /// drawn outside the fields, as [FindScope] holds them.
  var _finding = false;
  final _findWords = TextEditingController();
  final _findFocus = FocusNode();
  List<NoteHit> _hits = const [];
  var _hitAt = 0;
  Map<(String, FindingPart, String), FoundMarks> _findMarks = const {};

  /// The texts of the fields as [_hits] were found in them: the cursor
  /// moving finds nothing anew.
  String _foundIn = '';
  final _scroll = ScrollController();

  /// The group chosen on the bar at the page's bottom (obf-1239,
  /// obf-1286), by name, as this Device keeps it: all folded at first.
  late String? _chosenGroup = chosenEditorGroup(widget.notes.store);

  /// Chooses the group [name] on the bar, or folds it where it is chosen,
  /// and keeps that on this Device (obf-1286), in place of the settings
  /// each group kept before (obf-1239).
  void _toggleGroup(String name) {
    final store = widget.notes.store;
    final chosen = _chosenGroup == name ? null : name;
    setState(() => _chosenGroup = chosen);
    chosen == null
        ? store.removeLocalSetting(editorGroupOpenSetting)
        : store.setLocalSetting(editorGroupOpenSetting, chosen);
    for (final old in editorGroups) {
      store.removeLocalSetting(_oldGroupOpenSetting(old));
    }
  }

  /// What is selected in each Section's text only read, by its id: the
  /// words Search in the toolbar above it finds (obf-1055).
  final _readSelected = <String, String>{};

  /// Undo and Redo of what changed since the editor opened (obf-1051).
  final _history = EditHistory();

  /// The texts as the fields held them after their last change: what
  /// the next change changes.
  _Texts _texts = (note: '', sections: const {});

  /// Whether the editor puts text into the fields itself, as it shows
  /// what is stored: no typing for Undo.
  var _quiet = 0;

  /// The Note's text as stored when its fields last took it, and each
  /// Section's with a field by its id: what tells the blocks read out of
  /// a file since (obf-1234), which [_carryReadOut] puts into the fields.
  String? _noteTaken;
  final _sectionTaken = <String, String>{};

  /// Whether [_carryReadOut] is to run once the change of the log that
  /// asked for it is done.
  var _carrySoon = false;

  @override
  void initState() {
    super.initState();
    _load();
    _show();
    if (widget.find case final find?) {
      _finding = true;
      _findWords.text = find.query;
      _findAll();
      if (find.at case final at?) _hitAt = NoteHit.indexOf(_hits, at);
      _showHits();
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealHit());
    } else if (!widget.typeText && !widget.typeLines) {
      // Opens at the page of its text that was read (obf-1240).
      if (readLineOf(widget.noteId) case final line?) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _revealLine(line));
      }
    }
    _texts = _fieldTexts();
    _wideTyped();
    _text
      ..addListener(_typed)
      ..addListener(_findTyped)
      ..addListener(_textChanged)
      ..addListener(_placedChanged)
      ..addListener(_formattingChanged);
    _placedChanged();
    _formattingChanged();
    _name
      ..addListener(_typed)
      ..addListener(_nameTyped)
      ..addListener(_findTyped)
      ..addListener(_textChanged);
    _history.addListener(_historyChanged);
    _descriptionFocus.addListener(_descriptionFocused);
    widget.notes.store.addListener(_logChanged);
    _lifecycle = AppLifecycleListener(onStateChange: _lifecycleChanged);
    // Fire and forget: a draft cut off mid-write reads as none, and
    // anything else reaches the crash guard.
    unawaited(_restoreDraft());
  }

  /// The app's announcements, whose undos this editor follows (#268).
  Announcements? _announcements;

  /// The app's links between Notes, worked out in an isolate where the
  /// app hands one in (obf-1161): a newer read shows when it arrives.
  LinkedFromCache? _linkedFromCache;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lock = LockScope.of(context);
    if (lock != _lock) {
      _lock = lock;
      _readShopping();
      _setRelations(_readRelations());
    }
    final linked = LinkedFromScope.of(context);
    if (linked != _linkedFromCache) {
      _linkedFromCache?.removeListener(_linkedFromRead);
      _linkedFromCache = linked?..addListener(_linkedFromRead);
    }
    final announcements = AnnouncementsScope.of(context);
    if (announcements == _announcements) return;
    _announcements?.undone.removeListener(_undone);
    _announcements = announcements?..undone.addListener(_undone);
  }

  /// An undo at the top may have brought back what this editor shows: a
  /// Routine's or the Frog's badge, a Transcript, the "From …" badge.
  void _undone() {
    if (!mounted) return;
    _saveText();
    _reload();
  }

  @override
  void dispose() {
    _turn.dispose();
    widget.notes.store.removeListener(_logChanged);
    _linkedFromCache?.removeListener(_linkedFromRead);
    _announcements?.undone.removeListener(_undone);
    _history.dispose();
    _draftTimer?.cancel();
    _lifecycle.dispose();
    _text.dispose();
    _name.dispose();
    _descriptionFocus.dispose();
    _pasteEmpty.dispose();
    _selectingLines.dispose();
    _offersFormatting.dispose();
    _placedPhotos.dispose();
    _findWords.dispose();
    _findFocus.dispose();
    _scroll.dispose();
    _sessionDraft?.dispose();
    for (final field in _sectionTexts.values) {
      field.dispose();
    }
    super.dispose();
  }

  /// Going to the background may be the last chance before the app is
  /// killed: the text goes to the log.
  void _lifecycleChanged(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      setState(_saveText);
    }
  }

  /// The texts of the fields now: the Note's as typed, and each
  /// Section's by its id.
  _Texts _fieldTexts() => (
    note: _typedText,
    sections: {
      for (final MapEntry(key: id, value: field) in _sectionTexts.entries)
        id: field.text,
    },
  );

  /// A field changed: what was typed is a change for Undo (obf-1051),
  /// unless the editor put it there itself or a box only got its id.
  void _textChanged() {
    _wideTyped();
    final before = _texts;
    final now = _texts = _fieldTexts();
    if (_quiet > 0 || _history.running) return;
    final change = _changeOf(before, now);
    if (change == null) return;
    _history.typed(
      undo: () => _putTexts(before),
      redo: () => _putTexts(now),
      change: change.change,
      wordStart: change.wordStart,
    );
  }

  /// What was typed from [before] to [now], in the first text that
  /// changed other than in its boxes' ids; null for nothing.
  static ({TypedChange change, bool wordStart})? _changeOf(
    _Texts before,
    _Texts now,
  ) {
    final pairs = [
      (before.note, now.note),
      for (final MapEntry(key: id, value: text) in now.sections.entries)
        if (before.sections[id] case final old?) (old, text),
    ];
    for (final (old, text) in pairs) {
      if (old == text) continue;
      final (a, b) = (withoutIds(old), withoutIds(text));
      if (a != b) return typedChange(a, b);
    }
    return null;
  }

  /// Puts [texts] back into the fields, the cursor where they changed.
  void _putTexts(_Texts texts) {
    if (_named) {
      _putText(_name, NoteKinds.name(texts.note));
      _putText(_text, NoteKinds.description(texts.note));
    } else {
      _putText(_text, texts.note);
    }
    for (final MapEntry(key: id, value: text) in texts.sections.entries) {
      if (_sectionTexts[id] case final field?) _putText(field, text);
    }
  }

  /// Puts [text] into [field], the cursor after what changed. Outside
  /// what changed the field keeps its own text, the ids of its boxes in
  /// it (ADR 0035): a box stored meanwhile keeps its ticks.
  static void _putText(TextEditingController field, String text) {
    final old = field.text;
    final (a, b) = (withoutIds(old), withoutIds(text));
    if (a == b) return;
    var head = 0;
    while (head < a.length &&
        head < b.length &&
        a.codeUnitAt(head) == b.codeUnitAt(head)) {
      head++;
    }
    var tail = 0;
    while (tail < a.length - head &&
        tail < b.length - head &&
        a.codeUnitAt(a.length - 1 - tail) ==
            b.codeUnitAt(b.length - 1 - tail)) {
      tail++;
    }
    final kept = old.substring(0, idFreeOffset(old, head));
    final from = idFreeOffset(text, head);
    final to = idFreeOffset(text, b.length - tail);
    final put = to > from ? text.substring(from, to) : '';
    field.value = TextEditingValue(
      text: kept + put + old.substring(idFreeOffset(old, a.length - tail)),
      selection: TextSelection.collapsed(offset: kept.length + put.length),
    );
  }

  /// Runs [put], which puts what is stored into the fields: no typing.
  void _quietly(VoidCallback put) {
    _quiet++;
    try {
      put();
    } finally {
      _quiet--;
    }
  }

  /// Undo or Redo became possible or no longer is.
  void _historyChanged() {
    if (mounted) setState(() {});
  }

  /// Undo in the top bar (obf-1051): what was typed into a Line and not
  /// stored yet is stored first, as a step of its own, then the last step
  /// goes back. The fields' typing is not written first: what is taken
  /// back never reaches the log.
  void _undo() {
    _lines.keep();
    _history.undo();
    _afterSteps();
  }

  void _redo() {
    _lines.keep();
    _history.redo();
    _afterSteps();
  }

  /// "Revert all changes" in ⋮: after one question every step goes back,
  /// to the Note as it was opened; Redo brings them back one by one.
  Future<void> _revertAll() async {
    final t = context.t;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.revertAllQuestion),
        content: Text(t.revertAllBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: ActionWords(Icons.close, Text(t.cancel)),
          ),
          TextButton(
            key: const ValueKey('revert-all-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: ActionWords(
              Icons.reply_all_outlined,
              Text(t.revertAllConfirm),
            ),
          ),
        ],
      ),
    );
    if (!mounted || sure != true) return;
    _lines.keep();
    _history.revertAll();
    _afterSteps();
  }

  /// Shows the Note as the steps left it, the fields as they hold it.
  void _afterSteps() {
    if (!mounted) return;
    setState(_load);
  }

  void _typed() {
    _pasteEmpty.value = false;
    _draftTimer?.cancel();
    _draftTimer = Timer(NoteEditorScreen.draftPause, _writeDraft);
  }

  /// The Note's text as typed: of a Note of a kind its name and its
  /// description joined (#188).
  String get _typedText =>
      _named ? NoteKinds.join(_name.text, _text.text) : _text.text;

  /// The text [stored] as the fields hold it once put into them; of a Note
  /// of a kind its line break after the name is a "\n".
  String _asTyped(String stored) => _named
      ? NoteKinds.join(NoteKinds.name(stored), NoteKinds.description(stored))
      : stored;

  /// Puts [text] into the fields, a Note of a kind's split into its name
  /// and description.
  void _setTyped(String text) {
    if (!_named) {
      _text.text = text;
      return;
    }
    _name.text = NoteKinds.name(text);
    _text.text = NoteKinds.description(text);
  }

  /// A name holds one line: at a line break, typed with Return or pasted,
  /// what follows goes to the start of the description, a line of its own
  /// before what it held, and the cursor follows it there.
  void _nameTyped() {
    final typed = _name.text;
    final name = NoteKinds.name(typed);
    if (name.length == typed.length) return;
    final rest = NoteKinds.description(typed);
    final description = _text.text;
    _name.value = TextEditingValue(
      text: name,
      selection: TextSelection.collapsed(offset: name.length),
    );
    _text.value = TextEditingValue(
      text: rest.isEmpty
          ? description
          : description.isEmpty
          ? rest
          : '$rest\n$description',
      selection: TextSelection.collapsed(offset: rest.length),
    );
    _openDescription();
  }

  /// Unfolds the description; where it is edited, the cursor goes into
  /// it.
  void _openDescription({bool atEnd = false}) {
    setState(() => _descriptionOpen = true);
    final placed = _placed;
    if (placed == null || !placed.changes || !placed.note.textEditable) return;
    if (atEnd) {
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _descriptionFocus.requestFocus();
    });
  }

  /// An edited description shows whole while it is edited, and folds
  /// when the cursor leaves it.
  void _descriptionFocused() {
    final open = _descriptionFocus.hasFocus;
    if (open == _descriptionOpen || !mounted) return;
    setState(() => _descriptionOpen = open);
  }

  /// Folds the description again.
  void _foldDescription() {
    _descriptionFocus.unfocus();
    setState(() => _descriptionOpen = false);
  }

  /// Keeps the text as typed in a draft while it differs from the Note's.
  void _writeDraft() {
    final note = _placed?.note;
    if (note == null || !note.textEditable) return;
    final text = _typedText;
    if (text.trim().isEmpty || text.trim() == _asTyped(note.text)) {
      unawaited(widget.drafts.delete(note.id));
    } else {
      unawaited(
        widget.drafts.write(note.id, (
          text: text,
          saved: widget.notes.store.clock().toUtc(),
        )),
      );
    }
  }

  /// Puts a draft newer than the Note's text back into the field, unless
  /// the user already started typing; an older draft is dropped.
  Future<void> _restoreDraft() async {
    final draft = await widget.drafts.read(widget.noteId);
    if (!mounted || draft == null) return;
    final note = _placed?.note;
    final setAt = widget.notes.textSetAt(widget.noteId);
    if (note == null || setAt == null || !note.textEditable) return;
    if (draft.saved.isAfter(setAt) && draft.text.trim() != note.text) {
      if (_typedText == _asTyped(note.text)) {
        _quietly(() => _setTyped(draft.text));
      }
    } else {
      unawaited(widget.drafts.delete(widget.noteId));
    }
  }

  /// The button that turns the page comes as a table or code is typed and
  /// goes with it; a text read out of a file counts as it was stored.
  void _wideTyped() {
    (String, String) typed(TagTextController field) => (
      field.code
          ? TextFormats.code
          : field.markdown
          ? TextFormats.markdown
          : TextFormats.plain,
      field.text,
    );
    final texts = [
      typed(_text),
      for (final section in _sections)
        switch (_sectionTexts[section.id]) {
          final field? => typed(field),
          null => (section.textFormat, section.text),
        },
    ];
    // The cursor moved: nothing to read again.
    if (listEquals(texts, _wideTexts)) return;
    _wideTexts = texts;
    final wide = texts.any((text) => holdsWide(text.$1, text.$2));
    if (wide != _wide) setState(() => _wide = wide);
  }

  void _load() {
    final note = widget.notes.byId(widget.noteId);
    _placed = note == null ? null : placeNote(widget.places, note);
    // An image of the text shows only one of the Note's photos (ADR 0060).
    _text.photos = note?.photos ?? const [];
    _readShopping();
    _amends = widget.notes.store.mayWriteIn(widget.noteId);
    final lists = Checklists(widget.notes.store);
    final shopping = ShoppingLists(widget.notes.store);
    final logins = Logins(widget.notes.store);
    final persons = PersonNotes(widget.notes.store);
    _onAgenda =
        checklistOnAgendaEntry(lists, widget.noteId, _reload) ??
        shoppingOnAgendaEntry(shopping, widget.noteId, _reload);
    _newReappear = shopping.isShoppingList(widget.noteId)
        ? (
            reappear: shopping.newReappear(widget.noteId),
            changes: shopping.maySetNewReappear(widget.noteId),
          )
        : null;
    _selectsLines =
        shopping
            .byNote(widget.noteId, deviceWallClock)
            ?.lines
            .any((line) => shopping.mayEdit(line.id)) ??
        false;
    if (!_selectsLines) _selectingLines.value = null;
    _kind = NoteKinds(widget.notes.store).of(widget.noteId);
    final changes = _placed?.changes ?? false;
    // Back to a plain Note where its text may change, as the card's ⋮.
    final plainable = changes && (note?.textEditable ?? false);
    // As the card's "Make it a Tally": only a Note in the lists.
    final listed = changes && note != null && !note.isTrashed && !note.isMerged;
    final advanced = widget.notes.store.advanced;
    final setup = _setup = _kind == NoteKind.session
        ? Sessions(widget.notes.store).setupOf(widget.noteId)
        : null;
    _setsUp = setup != null && listed;
    // Its controller is in no widget: the weekdays are a badge here. The
    // pool's tag filter stays while the page is open (#220).
    final picked = _sessionDraft?.picked ?? const <String>{};
    _sessionDraft?.dispose();
    _sessionDraft = setup == null
        ? null
        : (SessionDraft.of(widget.notes.store, widget.noteId, setup)
            ..picked.addAll(picked));
    _kinds = switch (_kind) {
      // A Code text becomes no other kind (#213).
      NoteKind.plain when note?.textFormat == TextFormats.code => const {},
      NoteKind.plain => {
        if (lists.mayMake(widget.noteId)) NoteKind.checklist,
        if (shopping.mayMake(widget.noteId)) NoteKind.shoppingList,
        // Made only in Advanced (#197).
        if (listed && advanced) NoteKind.tally,
        if (listed && advanced) NoteKind.session,
        if (logins.mayMake(widget.noteId)) NoteKind.login,
        if (persons.mayMake(widget.noteId)) NoteKind.person,
        if (AccountNotes(widget.notes.store).mayMake(widget.noteId))
          NoteKind.account,
      },
      NoteKind.checklist => {
        if (plainable) NoteKind.plain,
        if (shopping.maySwitch(widget.noteId)) NoteKind.shoppingList,
      },
      NoteKind.shoppingList => {
        if (plainable) NoteKind.plain,
        if (shopping.maySwitch(widget.noteId)) NoteKind.checklist,
      },
      // No way leads out of a Tally.
      NoteKind.tally => const {},
      NoteKind.session => {if (listed) NoteKind.plain},
      // Back to a Plain Note, its fields lines of its text (obf-1195).
      NoteKind.login => {if (logins.mayChange(widget.noteId)) NoteKind.plain},
      // Back to a Plain Note, its fields kept unseen (obf-1241).
      NoteKind.person => {if (persons.mayChange(widget.noteId)) NoteKind.plain},
      // An Account stays an Account, so its Transactions never hide
      // (obf-1245).
      NoteKind.account => const {},
    };
    _sections = widget.notes.sections(widget.noteId);
    _wideRead = [
      ...?note?.attachmentTexts.values,
      for (final section in _sections) ...section.attachmentTexts.values,
    ].any((text) => holdsWide(TextFormats.markdown, text));
    _sectionBeside = {
      for (final section in _sections)
        section.id: photosBesideText(
          section.textFormat,
          section.text,
          section.photos,
        ),
    };
    _readLinkedFromSoon();
    _routines = _routineBook.ofNote(widget.noteId);
    _open = note == null || note.isTrashed
        ? const []
        : [
            for (final open in Alarms(
              widget.notes.store,
            ).openOf(widget.noteId, deviceWallClock))
              if (widget.notes.store.mayCheckOff(open.routine.id)) open,
          ];
    _newerRoutines = _routineBook.newerOfNote(widget.noteId);
    _frog = note == null || note.isTrashed
        ? null
        : badgeFrog(_frogs, widget.noteId, deviceWallClock);
    final notes = widget.notes;
    final store = notes.store;
    final files = [
      if (note != null) (note.id, note.photos, note.recordings),
      for (final section in _sections)
        (section.id, section.photos, section.recordings),
    ];
    _removable = {
      for (final (id, photos, recordings) in files) ...[
        for (final hash in photos)
          if (notes.mayRemovePhoto(id, hash)) (id, hash),
        for (final hash in recordings)
          if (notes.mayRemoveRecording(id, hash)) (id, hash),
      ],
    };
    // Read out again only into a text that may take it (obf-1234): one
    // in a format known here, of a Note this Device may change.
    final takes = {
      if (note != null && note.textEditable) note.id,
      for (final section in _sections)
        if (section.textEditable) section.id,
    };
    _remakeable = {
      for (final (id, photos, recordings) in files)
        if (takes.contains(id) && store.mayChange(id)) ...[
          for (final hash in photos)
            if (notes.photoBytes(hash) != null) (id, hash),
          for (final hash in recordings)
            if (notes.recordingBytes(hash) != null) (id, hash),
        ],
    };
    final attached = [
      if (note != null) (note.id, note.attachments),
      for (final section in _sections) (section.id, section.attachments),
    ];
    _fileRemovable = {
      for (final (id, files) in attached)
        for (final file in files)
          if (notes.mayRemoveAttachment(id, file.hash)) (id, file.hash),
    };
    _fileReadable = {
      for (final (id, files) in attached)
        if (takes.contains(id) && store.mayChange(id))
          for (final file in files)
            // Not one left to a computer (Q645).
            if (file.kind.hasText && !file.computer) (id, file.hash),
    };
    _capturedRemovable = {
      for (final id in [?note?.id, for (final section in _sections) section.id])
        for (final detail in CapturedDetail.values)
          if (notes.mayRemoveCaptured(id, detail)) (id, detail),
    };
    // Ticks wherever this Device holds a role, unless in the trash.
    final ticks = note != null && !note.isTrashed;
    final shows = _showsTicks = showsTicks(store, widget.noteId);
    _hiddenFromAi = hiddenFromAiEntry(store, widget.noteId, _reload);
    _star = starEntry(store, widget.noteId, _reload);
    _hiddenByOther = store
        .hiddenFromAiBy(widget.noteId)
        .any((mark) => mark != widget.noteId);
    BoxTicking ticking(String id, List<ShownBox> boxes) => BoxTicking(
      notes: notes,
      entity: id,
      ticks: {for (final box in boxes) box.id: ?box.last},
      mayTick: ticks && store.mayWriteIn(id),
      showTicks: shows,
      changed: _reload,
    );
    _ticking = note == null ? null : ticking(note.id, note.boxes);
    _text.boxes = _ticking;
    _name.boxes = _ticking;
    _sectionTicking = {
      for (final section in _sections)
        section.id: ticking(section.id, section.boxes),
    };
    _hasBoxes =
        (note?.boxes.isNotEmpty ?? false) ||
        _sections.any((section) => section.boxes.isNotEmpty);
    _loadSectionTexts(editable: note != null && !note.isTrashed);
    _wideTyped();
    _merges = notes.kindMerges(widget.noteId);
    _relates =
        listed &&
        Relations(store).heldBy(widget.noteId).length < RelationKeys.maxPerNote;
    _setRelations(_readRelations());
    // A Plain Note's own text and each of its Sections' with a field, a
    // Plain Note merged into it too (obf-1236).
    final kinds = NoteKinds(store);
    _splits = _kind != NoteKind.plain || note == null || note.isTrashed
        ? const {}
        : {
            if (changes && note.textEditable) note.id,
            for (final id in _sectionTexts.keys)
              if (notes.byId(id) == null || kinds.of(id) == NoteKind.plain) id,
          };
    // What the find bar found, in the Note as read now.
    if (_finding) _findAll();
    _formattingChanged();
  }

  /// Opens the find bar (obf-1047), finding [words] when given, else what
  /// it found last, the cursor in its field; open, the cursor goes there.
  /// The magnifier in the top bar opens it.
  void _openFind([String words = '']) {
    setState(() {
      if (words.isNotEmpty) {
        _findWords.text = words;
        _hitAt = 0;
      }
      _finding = true;
      _findAll();
    });
    if (words.isEmpty) {
      _findFocus.requestFocus();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealHit());
    }
  }

  /// Closes the find bar: nothing is drawn as found any more.
  void _closeFind() {
    setState(() {
      _finding = false;
      _hits = const [];
      _hitAt = 0;
      _foundIn = '';
      _showHits();
    });
  }

  /// The find bar's words changed: their first place shows.
  void _findChanged(String _) {
    setState(() {
      _hitAt = 0;
      _findAll();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealHit());
  }

  /// ↑ or ↓ in the find bar: the place [by] before or after the one shown,
  /// from the last on to the first and back.
  void _stepHit(int by) {
    if (_hits.isEmpty) return;
    final from = _hitAt;
    setState(() {
      _hitAt = (_hitAt + by) % _hits.length;
      _showHits();
    });
    final down = _hitAt > from;
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealHit(down));
  }

  /// Scrolls the place shown into sight; a folded description it lies in
  /// unfolds first, without the cursor.
  /// Scrolls the line [line] of the Note's text to the top of the page,
  /// as far as the page scrolls: where its page was read (obf-1240). The
  /// cursor stays where it was and the keyboard down.
  void _revealLine(int line) {
    if (!mounted) return;
    final offset = TextPages.span(_text.text, (first: line, last: line)).$1;
    RenderEditable? editable;
    void visit(Element element) {
      if (editable != null) return;
      if (element.widget.key == const ValueKey('note-text')) {
        void inside(RenderObject render) {
          if (editable != null) return;
          if (render is RenderEditable) {
            editable = render;
          } else {
            render.visitChildren(inside);
          }
        }

        if (element.findRenderObject() case final render?) inside(render);
        return;
      }
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    final found = editable;
    if (found == null || !_scroll.hasClients) return;
    final caret = found.getLocalRectForCaret(TextPosition(offset: offset));
    final room = _scroll.position.viewportDimension * 0.9;
    found.showOnScreen(
      rect: Rect.fromLTWH(caret.left, caret.top, caret.width, room),
    );
  }

  void _revealHit([bool down = true]) {
    if (!mounted || _hits.isEmpty) return;
    final hit = _hits[_hitAt];
    if (_named && identical(hit.field, _text) && !_descriptionOpen) {
      setState(() => _descriptionOpen = true);
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealHit(down));
      return;
    }
    unawaited(revealFound(context, _scroll, down: down));
  }

  /// A field's text changed: what the find bar finds is found anew in
  /// it. A move of the cursor finds nothing anew.
  void _findTyped() {
    if (!_finding || !mounted || _findSource() == _foundIn) return;
    setState(_findAll);
  }

  /// The texts of all the fields, as [_foundIn] keeps them.
  String _findSource() => [
    _name.text,
    _text.text,
    for (final field in _sectionTexts.values) field.text,
  ].join('\u0000');

  /// Finds the find bar's words in the Note as the page shows it, the
  /// fields as they hold their texts now, in the page's order: the
  /// Note's text, then, for a plain Note, its Sections, then its files'
  /// names; a Note of a kind's Sections come last. Each Section is its
  /// text and then its files' names.
  void _findAll() {
    _foundIn = _findSource();
    final note = _placed?.note;
    final query = _findWords.text;
    if (note == null || query.trim().isEmpty) {
      _hits = const [];
      _hitAt = 0;
      _showHits();
      return;
    }
    final format = note.textFormat;
    List<NoteHit> media(String? section, List<Attachment> files) => [
      for (final file in files)
        ...NoteHit.inText(
          file.name,
          TextFormats.plain,
          query,
          part: FindingPart.fileName,
          key: file.hash,
          section: section,
        ),
    ];

    List<NoteHit> ofSection(Section section) => [
      if (_sectionTexts[section.id] case final field?)
        ...NoteHit.inField(
          field,
          section.textFormat,
          query,
          section: section.id,
        )
      else
        ...NoteHit.inText(
          section.shownText,
          section.textFormat,
          query,
          part: FindingPart.text,
          section: section.id,
        ),
      ...media(section.id, section.attachments),
    ];
    final hits = [
      if (_named) ...[
        ...NoteHit.inField(_name, format, query),
        ...NoteHit.inField(
          _text,
          format,
          query,
          shift: TextBoxes.shown(_name.text).text.length + 1,
        ),
      ] else ...[
        ...NoteHit.inField(_text, format, query),
        for (final section in _sections) ...ofSection(section),
      ],
      ...media(null, note.attachments),
      if (_named)
        for (final section in _sections) ...ofSection(section),
    ];
    _hits = hits;
    _hitAt = hits.isEmpty ? 0 : _hitAt.clamp(0, hits.length - 1);
    _showHits();
  }

  /// Hands the places found to the fields and to [_findMarks], the one
  /// shown as the current one; they show once the page is built again.
  void _showHits() {
    final inFields = <TagTextController, List<(int, int)>>{};
    final currents = <TagTextController, int>{};
    final elsewhere = <Finding>[];
    int? current;
    for (final (i, hit) in _hits.indexed) {
      if (hit.field case final field?) {
        final list = inFields.putIfAbsent(field, () => []);
        if (i == _hitAt) currents[field] = list.length;
        list.add((hit.start, hit.end));
        continue;
      }
      if (i == _hitAt) current = elsewhere.length;
      elsewhere.add(
        Finding(
          part: hit.part,
          key: hit.key,
          section: hit.section,
          start: hit.start,
          end: hit.end,
          line: 0,
          cell: null,
          context: '',
          contextStart: 0,
          contextEnd: 0,
        ),
      );
    }
    for (final field in [_name, _text, ..._sectionTexts.values]) {
      field.found = switch (inFields[field]) {
        final ranges? => FoundMarks(ranges, currents[field]),
        null => null,
      };
    }
    _findMarks = foundMarksOf(widget.noteId, elsewhere, current: current);
  }

  /// Gives each Section this Device may edit its field, and only those
  /// ([Notes.mayEditSection]), none while the Note is in the trash
  /// ([editable] false). What is typed in a field stays when the Sections
  /// are read again; only saving puts their stored text back into it.
  void _loadSectionTexts({required bool editable}) {
    final notes = widget.notes;
    final ids = {
      if (editable)
        for (final section in _sections)
          if (notes.mayEditSection(section.id)) section.id,
    };
    for (final id in [..._sectionTexts.keys]) {
      if (ids.contains(id)) continue;
      final gone = _sectionTexts.remove(id);
      _sectionTaken.remove(id);
      // Its field lets go of it in the next frame.
      if (gone != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => gone.dispose());
      }
    }
    for (final section in _sections) {
      if (!ids.contains(section.id)) continue;
      final field = _sectionTexts.putIfAbsent(
        section.id,
        () => TagTextController(hideMarks: _twoRows)
          ..markdown = section.textFormat == TextFormats.markdown
          ..text = section.text
          ..addListener(_findTyped)
          ..addListener(_textChanged),
      );
      _sectionTaken.putIfAbsent(section.id, () => section.text);
      field.boxes = _sectionTicking[section.id];
      field.photos = section.photos;
      // Its own format and language (obf-1236).
      field.code = section.textFormat == TextFormats.code;
      field.codeLanguage = section.codeLanguage;
    }
  }

  void _reload() => setState(_load);

  /// Whether the Notes linking here are to be read once the page shows.
  var _linkedFromAsked = false;

  /// Reads the Notes that link to this one once the page has shown and
  /// stopped sliding in, not before its first frame (obf-1069): working
  /// them out may take a while in a large store. Asked again after a
  /// change, it reads once; the Notes read before show meanwhile.
  void _readLinkedFromSoon() {
    if (_linkedFromAsked) return;
    _linkedFromAsked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final animation = ModalRoute.of(context)?.animation;
      if (animation == null || !animation.isAnimating) {
        _readLinkedFrom();
        return;
      }
      void shown(AnimationStatus status) {
        if (status.isAnimating) return;
        animation.removeStatusListener(shown);
        _readLinkedFrom();
      }

      animation.addStatusListener(shown);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _readLinkedFrom() {
    _linkedFromAsked = false;
    if (!mounted) return;
    final closed = LockScope.of(context)?.closedAreas ?? const <String>{};
    final linking =
        _linkedFromCache?.to(widget.noteId, closed: closed) ??
        Backlinks(widget.notes.store).to(widget.noteId, closed: closed);
    _showLinkedFrom(linking);
  }

  /// A newer read of the links arrived: shown once the page has asked
  /// for them.
  void _linkedFromRead() {
    if (!mounted || _linkedFromAsked) return;
    final closed = LockScope.of(context)?.closedAreas ?? const <String>{};
    final linking = _linkedFromCache?.held(widget.noteId, closed: closed);
    if (linking != null) _showLinkedFrom(linking);
  }

  void _showLinkedFrom(List<Note> linking) {
    if (linking.isEmpty && _linkedFrom.isEmpty) return;
    if (linking.length == _linkedFrom.length &&
        [
          for (var i = 0; i < linking.length; i++)
            linking[i].id == _linkedFrom[i].id &&
                linking[i].text == _linkedFrom[i].text,
        ].every((same) => same)) {
      return;
    }
    setState(() => _linkedFrom = linking);
  }

  /// The Note's History (#193); a text brought back there shows here, in
  /// the Note's field and its Sections'.
  Future<void> _openHistory() async {
    _saveText();
    final stored = _storedTexts();
    final used = await openNoteHistory(
      context,
      widget.notes,
      widget.places,
      widget.noteId,
    );
    if (!mounted || !used) return;
    _recordStored(stored);
    setState(() {
      _load();
      _show();
      _takeSections();
    });
  }

  /// Puts the Note's text as it is stored into the field, in its format;
  /// a Note of a kind's into its name and description fields (#188), the
  /// description folded.
  void _show() {
    final note = _placed?.note;
    _named = _kind != NoteKind.plain;
    _descriptionOpen = false;
    final markdown = note?.textFormat == TextFormats.markdown;
    _text.markdown = markdown;
    _name.markdown = markdown;
    _text.code = !_named && note?.textFormat == TextFormats.code;
    _text.codeLanguage = note?.codeLanguage;
    _quietly(() => _setTyped(note?.text ?? ''));
    _noteTaken = note?.text;
    _formattingChanged();
  }

  /// Writes the text when it changed; a blank text keeps the old one.
  /// Text read out of a file meanwhile goes into the fields first
  /// ([_carryReadOut]). The draft goes either way: the log now holds what
  /// counts. What was
  /// typed into the Lines is stored first, by anyone who may add them;
  /// the Sections' texts after it ([_saveSections]).
  void _saveText() {
    _draftTimer?.cancel();
    _carryReadOut();
    _lines.keep();
    _saveNoteText();
    _saveSections();
  }

  void _saveNoteText() {
    final note = _placed?.note;
    if (note == null || !(_placed?.changes ?? false)) return;
    unawaited(widget.drafts.delete(note.id));
    // A text in a format not known here is never overwritten.
    if (!note.textEditable) return;
    // An emptied name gets the stored one back: nothing of the
    // description becomes the name (#188).
    if (_named && _name.text.trim().isEmpty) {
      _takeStored(_name, NoteKinds.name(note.text));
    }
    final typed = _typedText;
    // The first format makes it formatted for good (ADR 0033).
    final formats = _text.markdown && note.textFormat != TextFormats.markdown;
    // A name and description left as they were write nothing (#188).
    if (typed == _asTyped(note.text) && !formats) return;
    final text = typed.trim();
    // An emptied text keeps the stored one.
    if (text.isEmpty || (text == note.text && !formats)) return;
    widget.notes.edit(
      note.id,
      text,
      format: _text.markdown ? TextFormats.markdown : null,
    );
    _load();
    final stored = _placed?.note.text;
    _noteTaken = stored ?? _noteTaken;
    if (!_named || stored == null) {
      _takeStored(_text, stored);
      return;
    }
    _name.markdown = _text.markdown;
    _takeStored(_name, NoteKinds.name(stored));
    _takeStored(_text, NoteKinds.description(stored));
  }

  /// Writes the text of each Section whose field changed, as the Note's
  /// (#183): fixed in place, a blank text keeping the old one; each field
  /// then holds the text as it was kept.
  void _saveSections() {
    final notes = widget.notes;
    var saved = false;
    for (final MapEntry(key: id, value: field) in _sectionTexts.entries) {
      final section = notes.section(id);
      if (section == null || !notes.mayEditSection(id)) continue;
      final text = field.text.trim();
      final formats =
          field.markdown && section.textFormat != TextFormats.markdown;
      if (text.isEmpty || (text == section.text && !formats)) continue;
      notes.editSection(
        id,
        text,
        format: field.markdown ? TextFormats.markdown : null,
      );
      saved = true;
    }
    if (!saved) return;
    _load();
    _takeSections();
  }

  /// Takes the text of each Section with a field as it is stored back into
  /// its field, as [_takeStored] does.
  void _takeSections() {
    for (final section in _sections) {
      if (_sectionTexts[section.id] case final field?) {
        _takeStored(field, section.text);
        _sectionTaken[section.id] = section.text;
      }
    }
  }

  /// The log changed: text read out of a file into the Note or a Section
  /// meanwhile goes into its field ([_carryReadOut]), once the change is
  /// done and what the editor wrote itself is taken.
  void _logChanged() {
    if (_carrySoon) return;
    _carrySoon = true;
    scheduleMicrotask(() {
      _carrySoon = false;
      if (!mounted) return;
      if (_carryReadOut()) {
        setState(_load);
        return;
      }
      _showRelations();
    });
  }

  /// The Relations of the Note as the log has them now (obf-1237), its
  /// parts apart in their order (obf-1238), but those to a Note of a
  /// closed locked Area; cheap, the core keeps them until the log changes.
  _ReadRelations _readRelations() {
    final book = Relations(widget.notes.store);
    final closed = _lock?.closedAreas ?? const <String>{};
    return (
      related: book.relatedOf(widget.noteId, closed: closed),
      parts: book.partsOf(widget.noteId, closed: closed),
      orders: book.mayOrderParts(widget.noteId),
    );
  }

  /// Takes [read] as the Relations and parts shown, with who may remove
  /// them.
  void _setRelations(_ReadRelations read) {
    final book = Relations(widget.notes.store);
    _relations = read.related;
    _relationsRemovable = {
      for (final shown in read.related)
        if (book.mayRemove(shown.relation.holder)) shown.relation.holder,
    };
    final tallies = Tallies(widget.notes.store);
    _relationsAddEntry = {
      for (final shown in read.related)
        if (tallies.isTally(shown.other.id) &&
            widget.notes.store.mayWriteIn(shown.other.id))
          shown.other.id,
    };
    _parts = read.parts;
    _partsRemovable = {
      for (final shown in read.parts)
        if (book.mayRemove(shown.relation.holder)) shown.relation.holder,
    };
    _ordersParts = read.orders;
  }

  /// Shows the Relations and parts read again after a change of the log,
  /// such as a sync, where they changed.
  void _showRelations() {
    final read = _readRelations();
    bool same(ShownRelation a, ShownRelation b) =>
        a.relation.id == b.relation.id &&
        a.relation.holder == b.relation.holder &&
        a.relation.kind == b.relation.kind &&
        a.relation.note == b.relation.note &&
        a.outgoing == b.outgoing &&
        a.other.id == b.other.id &&
        a.other.text == b.other.text &&
        a.other.textFormat == b.other.textFormat;
    bool sameAll(List<ShownRelation> a, List<ShownRelation> b) =>
        a.length == b.length &&
        [for (var i = 0; i < a.length; i++) same(a[i], b[i])].every((s) => s);
    // A "Met" one shows its Tally's ticks, which change apart from it
    // (obf-1244).
    if (read.orders == _ordersParts &&
        sameAll(read.related, _relations) &&
        sameAll(read.parts, _parts) &&
        !read.related.any((r) => r.relation.kind == RelationKinds.met)) {
      return;
    }
    setState(() => _setRelations(read));
  }

  /// Puts the parts in [order], the ids of those shown, at once
  /// (obf-1238); what is typed is saved first.
  void _orderParts(List<String> order) {
    _saveText();
    try {
      Relations(widget.notes.store).orderParts(widget.noteId, order);
    } on ArgumentError {
      // A sync changed the parts or the right meanwhile: they show as
      // they are now.
    }
    _reload();
  }

  /// Relate to… (obf-1237): what is typed is saved first; the Relation
  /// made shows at the Note's end.
  Future<void> _relate() async {
    _saveText();
    await relateNote(context, widget.notes, widget.places, widget.noteId);
    if (!mounted) return;
    _reload();
  }

  /// Change Relation (obf-1352): what is typed is saved first; the
  /// Relation shows as changed.
  Future<void> _editRelation(ShownRelation shown) async {
    _saveText();
    await editRelation(context, widget.notes.store, shown);
    if (!mounted) return;
    _reload();
  }

  /// "Add entry" on a Relation's row to a Tally (obf-1352): what is typed
  /// is saved first; the row shows the Tally's counts with the entry.
  Future<void> _addRelatedEntry(String tally) async {
    _saveText();
    await addTallyEntry(context, widget.notes, tally);
    if (!mounted) return;
    _reload();
  }

  /// Puts the blocks read out of a file ([ExtractedText]) that were
  /// appended to the stored text of the Note or of a Section with a field
  /// since the field took it after what the field holds (obf-1234), the
  /// cursor where it was: the next save keeps both what was typed and
  /// them. A Note of a kind takes them into its description. Whether
  /// there were any.
  bool _carryReadOut() {
    final notes = widget.notes;
    var carried = false;
    void carry(TagTextController field, String? taken, String stored) {
      if (taken == null) return;
      final added = ExtractedText.appended(taken, stored);
      // Only blocks: what the editor wrote itself is no news to it.
      if (!added.startsWith(ExtractedText.scissors)) return;
      _quietly(
        () => field.value = field.value.copyWith(
          text: ExtractedText.append(field.text, added),
        ),
      );
      carried = true;
    }

    if (notes.byId(widget.noteId) case final note? when note.textEditable) {
      carry(_text, _noteTaken, note.text);
      _noteTaken = note.text;
    }
    for (final MapEntry(key: id, value: field) in _sectionTexts.entries) {
      if (notes.section(id) case final section? when section.textEditable) {
        carry(field, _sectionTaken[id], section.text);
        _sectionTaken[id] = section.text;
      }
    }
    return carried;
  }

  /// Takes the text as it was kept ([stored]) back into [field], its new
  /// boxes with their ids, so the next save keeps them and their ticks
  /// (ADR 0035); the cursor stays where it was in the text around it, the
  /// spaces around the text as typed.
  void _takeStored(TagTextController field, String? stored) =>
      _quietly(() => _keepStored(field, stored));

  void _keepStored(TagTextController field, String? stored) {
    if (stored == null) return;
    final value = field.value;
    final typed = value.text;
    final body = typed.trim();
    if (body == stored) return;
    final lead = typed.length - typed.trimLeft().length;
    final next =
        typed.substring(0, lead) + stored + typed.substring(lead + body.length);
    if (withoutIds(next) != withoutIds(typed)) {
      field.value = TextEditingValue(
        text: stored,
        selection: TextSelection.collapsed(offset: stored.length),
      );
      return;
    }
    int moved(int offset) =>
        offset < 0 ? offset : idFreeOffset(next, idFreeCount(typed, offset));
    final selection = value.selection;
    final composing = value.composing;
    field.value = TextEditingValue(
      text: next,
      selection: selection.copyWith(
        baseOffset: moved(selection.baseOffset),
        extentOffset: moved(selection.extentOffset),
      ),
      composing: composing.isValid
          ? TextRange(start: moved(composing.start), end: moved(composing.end))
          : composing,
    );
  }

  /// A tap on the box at [start] of the field, the Note's (its name's
  /// with [name]) or that of the Section [section], the finger at [at]:
  /// the text is kept first, so the box is the one stored, then its menu
  /// opens there (ADR 0035).
  Future<void> _tapBox(
    int start,
    Offset at, {
    String? section,
    bool name = false,
  }) async {
    final field = name
        ? _name
        : section == null
        ? _text
        : _sectionTexts[section];
    if (field == null) return;
    final id = TextBoxes.find(field.text)
        .where((box) => box.start == start)
        .firstOrNull
        ?.id;
    if (id == null) return;
    _saveText();
    setState(() {});
    final box = TextBoxes.find(field.text)
        .where((box) => box.id == id)
        .firstOrNull;
    final ticking = section == null ? _ticking : _sectionTicking[section];
    // Only a box of the text as stored can be ticked.
    final stored = section == null
        ? _placed?.note.boxes
        : _sections.where((s) => s.id == section).firstOrNull?.boxes;
    final kept = stored?.any((b) => b.id == id) ?? false;
    if (box == null || ticking == null || !kept) return;
    await openBoxMenu(
      context,
      at,
      id: id,
      state: ticking.stateOf(id, box.state),
      ticking: ticking,
    );
  }

  /// Shows after each box who ticked it last and when, or no more, for
  /// this Note on this Device.
  void _toggleTicks() {
    final store = widget.notes.store;
    final before = showsTicks(store, widget.noteId);
    setShowsTicks(store, widget.noteId, !before);
    _history.record(
      undo: () => setShowsTicks(store, widget.noteId, before),
      redo: () => setShowsTicks(store, widget.noteId, !before),
    );
    _reload();
  }

  /// Switches Hidden from AI with [toggle], the badge's (#267), as a
  /// step for Undo.
  void _toggleHiddenFromAi(VoidCallback toggle) {
    final store = widget.notes.store;
    final id = widget.noteId;
    final before = store.isMarkedHiddenFromAi(id);
    toggle();
    final after = store.isMarkedHiddenFromAi(id);
    if (before == after) return;
    void put(bool on) {
      if (store.isMarkedHiddenFromAi(id) == on) return;
      if (on && !store.mayHideFromAi(id)) return;
      store.setHiddenFromAi(id, on);
    }

    _history.record(undo: () => put(before), redo: () => put(after));
  }

  /// The "Show on the Agenda" badge's editor of a Shopping List (#186)
  /// or a Checklist (#219): the three ways as radio buttons, the one it
  /// has marked; a tap on another writes it and closes.
  Future<void> _editOnAgenda(ListOnAgendaChoice agenda) async {
    final t = context.t;
    final picked = await showDialog<ListOnAgenda>(
      context: context,
      builder: (context) => BadgeDialog(
        setting: t.checklistShowOnAgenda,
        icon: Icons.today_outlined,
        content: RadioColumn<ListOnAgenda>(
          value: agenda.shows,
          options: [
            for (final (value, label) in listOnAgendaOptions(t))
              RadioOption(
                key: ValueKey('shopping-agenda-${value.name}'),
                value: value,
                title: Text(label),
              ),
          ],
          onChanged: (picked) => Navigator.of(context).pop(picked),
        ),
      ),
    );
    if (!mounted || picked == null) return;
    final before = agenda.shows;
    agenda.choose(picked);
    if (before == picked) return;
    _history.record(
      undo: () => _onAgenda?.choose(before),
      redo: () => _onAgenda?.choose(picked),
    );
  }

  /// The "Reappear time for new Lines" badge's editor of a Shopping List
  /// (obf-1358): a Line's reappear time dialog, each pick written at
  /// once; the Lines it has keep theirs. Undo takes back the whole visit.
  Future<void> _editNewReappear() async {
    final id = widget.noteId;
    final shopping = ShoppingLists(widget.notes.store);
    if (!shopping.maySetNewReappear(id)) return;
    final before = shopping.newReappear(id);
    void put(Reappear reappear) {
      if (!shopping.maySetNewReappear(id)) return;
      shopping.setNewReappear(id, reappear);
    }

    await showDialog<void>(
      context: context,
      builder: (_) => ReappearDialog(
        current: before,
        setting: context.t.shoppingNewLinesReappear,
        // A sync while the dialog was open may have taken it away.
        pick: (picked) {
          if (mounted) put(picked);
        },
      ),
    );
    if (!mounted) return;
    final after = shopping.newReappear(id);
    _reload();
    if (before == after) return;
    _history.record(undo: () => put(before), redo: () => put(after));
  }

  void _setImportance(Importance picked) {
    _saveText();
    final before = _placed?.note.importance;
    widget.notes.setImportance(widget.noteId, picked);
    if (before != null && before != picked) {
      _history.record(
        undo: () => widget.notes.setImportance(widget.noteId, before),
        redo: () => widget.notes.setImportance(widget.noteId, picked),
      );
    }
    _reload();
  }

  /// The Importance badge's editor: the three as choice chips, the one
  /// it has marked; a tap on another writes it and closes.
  Future<void> _editImportance() async {
    final current = _placed?.note.importance;
    if (current == null) return;
    final t = context.t;
    final picked = await showDialog<Importance>(
      context: context,
      builder: (context) => BadgeDialog(
        setting: t.importance,
        icon: _importanceIcon,
        content: ChoiceChips<Importance>(
          value: current,
          options: [
            for (final (value, label) in [
              (Importance.unimportant, t.importanceUnimportant),
              (Importance.normal, t.importanceNormal),
              (Importance.important, t.importanceImportant),
            ])
              RadioOption(
                key: ValueKey('importance-${value.name}'),
                value: value,
                title: Text(label),
              ),
          ],
          onChanged: (picked) => Navigator.of(context).pop(picked),
        ),
      ),
    );
    if (!mounted || picked == null) return;
    _setImportance(picked);
  }

  /// The Captured badge's editor: the time, place, calendar event,
  /// Bluetooth device and app of the Capture Context, each on a line of
  /// its own, every detail but the time with a Remove where this Device
  /// may remove it (ADR 0037). It shows what is left after each. With
  /// [section] it is that Section's, opened from its line (#170).
  Future<void> _showCaptured(DateFormat when, {String? section}) =>
      showDialog<void>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialog) {
            final (id, capture) = switch (section) {
              null => (_placed?.note.id, _placed?.note.context),
              final section => (
                section,
                _sections.where((s) => s.id == section).firstOrNull?.context,
              ),
            };
            return BadgeDialog(
              setting: context.t.capturedHeading,
              icon: Icons.schedule,
              content: id == null || capture == null
                  ? const SizedBox.shrink()
                  : CaptureContextLines(
                      key: ValueKey(
                        section == null
                            ? 'captured-details'
                            : 'captured-details:$section',
                      ),
                      capture: capture,
                      when: when,
                      removable: _capturedOf(id),
                      onRemove: (detail) async {
                        await _removeCaptured(id, detail);
                        if (context.mounted) setDialog(() {});
                      },
                    ),
            );
          },
        ),
      );

  /// The details of the Note or Section [id] this Device may remove.
  Set<CapturedDetail> _capturedOf(String id) => {
    for (final (of, detail) in _capturedRemovable)
      if (of == id) detail,
  };

  /// Removes the captured [detail] of the Note or Section [id] after
  /// asking once; the capture time stays. A refusal is announced at the
  /// top with its cause; a detail a sync took meanwhile is gone already.
  Future<void> _removeCaptured(String id, CapturedDetail detail) async {
    _saveText();
    final t = context.t;
    final notes = widget.notes;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _RemoveDialog(
        title: id == widget.noteId
            ? t.removeCapturedQuestion(detail.name)
            : t.removeCapturedSectionQuestion(detail.name),
        detail: t.removeCapturedDetail,
      ),
    );
    if (!mounted) return;
    if (confirmed != true) return;
    final shown = id == widget.noteId
        ? notes.byId(id)?.context
        : notes
              .sections(widget.noteId)
              .where((section) => section.id == id)
              .firstOrNull
              ?.context;
    Object? refused;
    if (shown != null && shown.holds(detail)) {
      try {
        notes.removeCaptured(id, detail);
      } on Object catch (error) {
        refused = error;
      }
    }
    _reload();
    if (refused == null) return;
    final announcements = AnnouncementsScope.of(context);
    final navigator = Navigator.of(context);
    announcements?.announce(
      t.removeCapturedFailed,
      onTap: () => unawaited(
        showFailure(
          navigator.context,
          title: t.removeCapturedFailedTitle,
          cause: t.removeCapturedFailedCause,
          fix: t.removeCapturedFailedFix,
          details: 'remove captured ${detail.name}: $refused',
        ),
      ),
    );
  }

  /// The kind badge's editor (#188): the kinds as choice chips, the
  /// Note's marked, and those this Device may change it to; a tap on
  /// another changes it and closes.
  Future<void> _editKind() async {
    final t = context.t;
    final current = _kind;
    final picked = await showDialog<NoteKind>(
      context: context,
      builder: (context) => BadgeDialog(
        setting: t.badgeKind,
        icon: kindBadgeIcon,
        content: ChoiceChips<NoteKind>(
          value: current,
          options: [
            for (final kind in NoteKind.values)
              if (kind == current || _kinds.contains(kind))
                RadioOption(
                  key: ValueKey('kind-${kind.name}'),
                  value: kind,
                  title: Text(kindName(t, kind)),
                ),
          ],
          onChanged: (picked) => Navigator.of(context).pop(picked),
        ),
      ),
    );
    if (!mounted || picked == null || picked == current) return;
    await _changeKind(picked);
  }

  /// The text format badge's editor (#213): the formats the text may
  /// take, a formatted text never plain again (ADR 0033); a Code text's
  /// language under them (obf-1036), No language and each one the app
  /// knows, the person's own too (obf-1037), as radio buttons, a tap
  /// writing it and closing. With [section], the same for that Section's
  /// text alone, from the button beside its meta line (obf-1236).
  Future<void> _editFormat({String? section}) async {
    final ({String textFormat, String? codeLanguage})? now;
    if (section == null) {
      final note = _placed?.note;
      now = note == null
          ? null
          : (textFormat: note.textFormat, codeLanguage: note.codeLanguage);
    } else {
      final read = widget.notes.section(section);
      now = read == null
          ? null
          : (textFormat: read.textFormat, codeLanguage: read.codeLanguage);
    }
    if (now == null) return;
    final current = now.textFormat;
    final language = now.codeLanguage;
    final t = context.t;
    final editor = context;
    final store = widget.notes.store;
    final grammars = store.grammars;
    Widget formats(BuildContext context) => ChoiceChips<String>(
      value: current,
      options: [
        for (final format in [
          TextFormats.plain,
          TextFormats.markdown,
          TextFormats.code,
        ])
          if (format != TextFormats.plain || current != TextFormats.markdown)
            RadioOption(
              key: ValueKey('format-$format'),
              value: format,
              title: Text(textFormatName(t, format)),
            ),
      ],
      onChanged: (picked) => Navigator.of(context).pop(picked),
    );
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => BadgeDialog(
        setting: t.badgeTextFormat,
        icon: textFormatBadgeIcon,
        content: current != TextFormats.code
            ? formats(context)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  formats(context),
                  const SizedBox(height: 16),
                  Text(t.codeLanguage, style: sectionHeading(context)),
                  // A language this Device does not know is kept: none
                  // is marked until another is picked.
                  RadioColumn<String>(
                    value: language ?? '',
                    options: [
                      RadioOption(
                        key: const ValueKey('code-language-none'),
                        value: '',
                        title: Text(t.codeLanguageNone),
                      ),
                      for (final grammar in grammars.all)
                        RadioOption(
                          key: ValueKey('code-language-${grammar.scope}'),
                          value: grammar.scope,
                          title: Text(grammar.name),
                        ),
                    ],
                    onChanged: (scope) {
                      _setCodeLanguage(scope, section: section);
                      Navigator.of(context).pop();
                    },
                  ),
                  // The person's own grammars (obf-1285), out of the
                  // Settings.
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      key: const ValueKey('code-languages'),
                      onPressed: () {
                        Navigator.of(context).pop();
                        unawaited(openCodeLanguages(editor, store));
                      },
                      child: ActionWords(Icons.code, Text(t.grammarsOpen)),
                    ),
                  ),
                ],
              ),
      ),
    );
    if (!mounted || picked == null || picked == current) return;
    _setFormat(picked, section: section);
  }

  /// Writes the language the Code text is coloured by, [scope] or none
  /// for an empty one (obf-1036), and shows it so; with [section] that
  /// Section's own (obf-1236).
  void _setCodeLanguage(String scope, {String? section}) {
    final notes = widget.notes;
    String? language() => section == null
        ? _placed?.note.codeLanguage
        : notes.section(section)?.codeLanguage;
    if (section != null && !notes.mayEditSection(section)) return;
    final before = language() ?? '';
    notes.setCodeLanguage(section ?? widget.noteId, scope);
    if (before != scope) {
      _history.record(
        undo: () => _setCodeLanguage(before, section: section),
        redo: () => _setCodeLanguage(scope, section: section),
      );
    }
    setState(_load);
    if (section == null) _text.codeLanguage = language();
  }

  /// "Keep as code" after a paste that looks like code: the whole text
  /// becomes a Code text, in the language the paste's first line names,
  /// such as a `#!/bin/bash`, or else the whole text's; without one the
  /// language stays as it was (obf-1036).
  void _keepAsCode() {
    // The person's own grammars too (obf-1037).
    final grammars = widget.notes.store.grammars;
    final guess = grammars.guess(_pastedCode) ?? grammars.guess(_text.text);
    if (guess != null) _setCodeLanguage(guess.scope);
    _setFormat(TextFormats.code);
  }

  /// Puts the Note's text, as typed, into [format] (#213) and shows it
  /// so; with [section] that Section's text alone (obf-1236), the Note's
  /// own as it was.
  void _setFormat(String format, {String? section}) {
    _saveText();
    final notes = widget.notes;
    String? stored() => section == null
        ? _placed?.note.textFormat
        : notes.section(section)?.textFormat;
    if (section != null && !notes.mayEditSection(section)) return;
    final before = stored();
    notes.setFormat(section ?? widget.noteId, format);
    // A formatted text never becomes plain again (ADR 0033): that step
    // has no way back.
    if (before != null &&
        before != format &&
        !(before == TextFormats.plain && format == TextFormats.markdown)) {
      _history.record(
        undo: () => _setFormat(before, section: section),
        redo: () => _setFormat(format, section: section),
      );
    }
    if (section != null) {
      setState(_load);
      _sectionTexts[section]?.markdown = stored() == TextFormats.markdown;
      _takeSections();
      return;
    }
    _offersCode = false;
    setState(_load);
    _show();
  }

  /// Makes the Note the kind [kind], its text and Lines as typed kept
  /// first, then shows it as it is now: a list made of a plain Note's text
  /// has its first line as name and the rest as Lines, a plain Note made
  /// of a list every Line as a line of its text, and a list switched to
  /// the other kind of list the same Lines (ADR 0030). A Tally starts with
  /// the page of its first field.
  Future<void> _changeKind(NoteKind kind) async {
    _saveText();
    final before = _sortingBefore();
    final notes = widget.notes;
    final id = widget.noteId;
    final from = _kind;
    final text = notes.byId(id)?.text;
    final changed = switch ((_kind, kind)) {
      (NoteKind.session, NoteKind.plain) => _unmakeSession(),
      (NoteKind.login, NoteKind.plain) => _unmakeLogin(),
      (NoteKind.plain, NoteKind.login) => _makeLogin(),
      (NoteKind.person, NoteKind.plain) => _unmakePerson(),
      (NoteKind.plain, NoteKind.person) => _makePerson(),
      (NoteKind.shoppingList, NoteKind.plain) => shoppingListToPlain(notes, id),
      (_, NoteKind.plain) => checklistToPlain(notes, id),
      (NoteKind.plain, NoteKind.checklist) => makeChecklist(notes, id),
      (NoteKind.plain, NoteKind.shoppingList) => makeShoppingList(notes, id),
      (NoteKind.plain, NoteKind.tally) => await makeTally(context, notes, id),
      (NoteKind.plain, NoteKind.session) => await _makeSession(),
      (_, NoteKind.checklist || NoteKind.shoppingList) => _switchList(),
      // Asks for its currency first, so after every arm that reads the
      // context (obf-1245).
      (NoteKind.plain, NoteKind.account) => await _makeAccount(),
      _ => false,
    };
    // Between a Plain Note and the two lists there is a way back
    // (obf-1051); out of a Tally or a Session there is none here.
    const lists = {NoteKind.plain, NoteKind.checklist, NoteKind.shoppingList};
    if (changed && lists.contains(from) && lists.contains(kind)) {
      final after = notes.byId(id)?.text;
      _history.record(
        undo: () => _putKind(kind, from, text, fromText: false),
        redo: () => _putKind(from, kind, after, fromText: true),
      );
    }
    if (!mounted || !changed) return;
    // The first Login offers the Area for passwords (obf-1195), the
    // first Person the Area for people (obf-1241), before a sorting moves
    // on from the Note it left Unsorted with.
    if (kind == NoteKind.login || kind == NoteKind.person) {
      setState(_load);
      _show();
      if (kind == NoteKind.login) {
        await offerPasswordsArea(context, widget.notes.store, id);
      } else {
        await offerPeopleArea(context, widget.notes.store, id);
      }
      if (!mounted) return;
    }
    if (_movedOn(before)) return;
    setState(_load);
    _show();
  }

  /// Makes the Plain Note a Login of its text (obf-1195): its lines with
  /// a label or an address fill its fields, the rest stays its name and
  /// description. Whether it did.
  bool _makeLogin() {
    final logins = Logins(widget.notes.store);
    final picks = _loginPicks;
    _loginPicks = null;
    if (!logins.mayMake(widget.noteId)) return false;
    if (picks == null) {
      logins.make(widget.noteId);
    } else {
      logins.makeWith(
        widget.noteId,
        username: picks.username,
        password: picks.password,
        address: picks.address,
      );
    }
    return true;
  }

  /// What "Make a Login" was given (obf-1287), for [_makeLogin] to make
  /// the Login with; null for the Kind badge's.
  LoginPicks? _loginPicks;

  /// "Make a Login…" under This Note (obf-1287): asks for the Login's web
  /// address, username and password among the lines of the Note's text as
  /// typed, then makes it a Login with them as the Kind badge does.
  Future<void> _makeLoginOfLines() async {
    _saveText();
    final note = widget.notes.byId(widget.noteId);
    if (note == null) return;
    final picks = await askLoginPicks(
      context,
      note.text,
      markdown: note.textFormat == TextFormats.markdown,
    );
    if (picks == null || !mounted) return;
    _loginPicks = picks;
    await _changeKind(NoteKind.login);
  }

  /// Makes the Login a Plain Note again (obf-1195), its fields lines of
  /// its text. Whether it did.
  bool _unmakeLogin() {
    final logins = Logins(widget.notes.store);
    if (!logins.mayChange(widget.noteId)) return false;
    logins.toPlain(widget.noteId);
    return true;
  }

  /// Makes the Plain Note a Person (obf-1241): its text stays, its first
  /// line the name and the rest the description; fields it had as a
  /// Person before come back. Whether it did.
  bool _makePerson() {
    final persons = PersonNotes(widget.notes.store);
    if (!persons.mayMake(widget.noteId)) return false;
    persons.make(widget.noteId);
    return true;
  }

  /// Makes the Plain Note an Account (obf-1245) in the currency asked
  /// for, its field holding the one of this Device's region; its text
  /// stays, its first line the name. Whether it did.
  Future<bool> _makeAccount() async {
    final accounts = AccountNotes(widget.notes.store);
    if (!accounts.mayMake(widget.noteId)) return false;
    final code = await askAccountCurrency(
      context,
      WidgetsBinding.instance.platformDispatcher.locale.countryCode,
    );
    if (code == null || !mounted || !accounts.mayMake(widget.noteId)) {
      return false;
    }
    accounts.make(widget.noteId, code);
    return true;
  }

  /// Makes the Person a Plain Note again (obf-1241), its fields kept
  /// unseen; what was typed in them is written first ([_saveText]).
  /// Whether it did.
  bool _unmakePerson() {
    final persons = PersonNotes(widget.notes.store);
    if (!persons.mayChange(widget.noteId)) return false;
    persons.toPlain(widget.noteId);
    return true;
  }

  /// Makes the Note of the kind [from] the kind [to] again for Undo and
  /// Redo, with [text] as its text then; a plain text becomes a list as
  /// "Make it a list" made it with [fromText], else its first line
  /// staying its name.
  void _putKind(
    NoteKind from,
    NoteKind to,
    String? text, {
    required bool fromText,
  }) {
    final notes = widget.notes;
    final store = notes.store;
    final id = widget.noteId;
    if (NoteKinds(store).of(id) != from) return;
    _saveText();
    final lists = Checklists(store);
    final shopping = ShoppingLists(store);
    switch ((from, to)) {
      case (NoteKind.shoppingList, NoteKind.plain):
        shoppingListToPlain(notes, id);
      case (NoteKind.checklist, NoteKind.plain):
        checklistToPlain(notes, id);
      case (NoteKind.plain, NoteKind.checklist) when lists.mayMake(id):
        fromText ? lists.makeFromText(id) : lists.make(id);
      case (NoteKind.plain, NoteKind.shoppingList) when shopping.mayMake(id):
        fromText ? shopping.makeFromText(id) : shopping.make(id);
      case (NoteKind.checklist || NoteKind.shoppingList, _):
        _switchList();
      default:
        return;
    }
    final note = notes.byId(id);
    if (text != null &&
        text.trim().isNotEmpty &&
        note != null &&
        note.textEditable &&
        note.text != text &&
        store.mayChange(id)) {
      notes.edit(id, text);
    }
    setState(_load);
    _show();
  }

  /// The setup's page of a Session made of the plain Note; whether it
  /// was made.
  Future<bool> _makeSession() =>
      makeSession(context, widget.notes, widget.places, widget.noteId);

  /// Makes the Session a plain Note again; its Routines then run plain,
  /// their picks and entries kept (ADR 0039). Whether it did.
  bool _unmakeSession() {
    final sessions = Sessions(widget.notes.store);
    // A sync while the dialog was open may have changed it.
    if (!sessions.isSessionNote(widget.noteId)) return false;
    sessions.unmake(widget.noteId);
    return true;
  }

  /// Writes the pool and the count as the Session's page changed them in
  /// [draft], the one it shows, read again since or not.
  void _sessionChanged(SessionDraft draft) {
    final setup = _setup;
    if (setup == null) return;
    draft.write(setup);
    _reload();
  }

  /// "New Tally" in the Session's pool.
  Future<void> _newPoolTally() async {
    _saveText();
    await addPoolTally(
      context,
      widget.notes,
      widget.noteId,
      text: _sessionDraft?.newTallyText ?? '',
    );
    if (!mounted) return;
    _reload();
  }

  /// Switches a Checklist to a Shopping List or back, its Lines carried
  /// over; whether it did.
  bool _switchList() {
    final shopping = ShoppingLists(widget.notes.store);
    // A sync while the dialog was open may have changed it.
    if (!shopping.maySwitch(widget.noteId)) return false;
    shopping.switchList(widget.noteId, deviceWallClock);
    return true;
  }

  /// Where the finger went down on the Add group's "+" last, for its
  /// menu to open there.
  Offset? _addAt;

  /// The Add group's "+" (obf-1117): an outlined button, as the others
  /// of its group are, its words for the screen reader and the tooltip;
  /// its menu opens at the finger, at its middle for a screen reader's
  /// tap.
  Widget _addButton(AppLocalizations t) => Builder(
    builder: (context) => Listener(
      onPointerDown: (event) => _addAt = event.position,
      child: Tooltip(
        message: t.routineOrReminder,
        excludeFromSemantics: true,
        child: OutlinedButton(
          key: const ValueKey('badge-add'),
          onPressed: () {
            final box = context.findRenderObject() as RenderBox?;
            final at =
                _addAt ??
                (box == null
                    ? Offset.zero
                    : box.localToGlobal(box.size.center(Offset.zero)));
            _addAt = null;
            unawaited(_addMenu(at));
          },
          child: ActionIcon(
            Icon(Icons.add, size: 18, semanticLabel: t.routineOrReminder),
            t.routineOrReminder,
          ),
        ),
      ),
    ),
  );

  /// The "+" button's menu at the finger [at]: Remind me…, Frog and
  /// Session, each spawned as the card's menu does; on a Session Note no
  /// Session, as a Routine of it runs it already (#191); no Frog while
  /// one is open (#259); in Simple only Remind me… (#197, #344).
  Future<void> _addMenu(Offset at) async {
    final t = context.t;
    final advanced = widget.notes.store.advanced;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final picked = await showMenu<Spawn>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        for (final (spawn, icon, label) in [
          // One way in for a Routine or Reminder, starting as a
          // Reminder (#344).
          (Spawn.remind, const Icon(Icons.notifications_outlined), t.remindMe),
          // Sessions are made only in Advanced (#197); the Frog has its
          // badge under This Note (obf-1327).
          // A Code text becomes no Session (#213).
          if (advanced &&
              _kind != NoteKind.session &&
              _placed?.note.textFormat != TextFormats.code)
            (Spawn.session, const Icon(Icons.fitness_center), t.spawnSession),
        ])
          PopupMenuItem(
            key: ValueKey('spawn-${spawn.name}'),
            value: spawn,
            child: ActionRow(icon: icon, words: Text(label)),
          ),
      ],
    );
    if (!mounted || picked == null) return;
    await _spawn(picked);
  }

  /// The icon of the Importance, in its badge and its editor.
  static const _importanceIcon = Icons.flag_outlined;

  /// The icon of Area and Topic, in its badge, the Area's colour.
  static const _placeIcon = Icons.folder_outlined;

  /// Under the text after a paste that looks like code (#213): says so
  /// and offers to keep the whole text as code; Close lets it be.
  Widget _codeOffer(AppLocalizations t) => Padding(
    key: const ValueKey('code-offer'),
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      children: [
        Icon(textFormatIcon(TextFormats.code), size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(t.codePasted)),
        TextButton(
          key: const ValueKey('keep-as-code'),
          onPressed: _keepAsCode,
          child: ActionWords(Icons.check, Text(t.keepAsCode)),
        ),
        IconButton(
          key: const ValueKey('code-offer-close'),
          tooltip: t.close,
          onPressed: () => setState(() => _offersCode = false),
          icon: ActionIcon(Icon(Icons.close), t.close),
        ),
      ],
    ),
  );

  /// Under the text while a block read out into the plain text uses a
  /// format (obf-1235): one tap shows the whole text as formatted text,
  /// as the format badge does, its words as written (ADR 0033).
  Widget _formattingOffer(AppLocalizations t) => Padding(
    key: const ValueKey('formatting-offer'),
    padding: const EdgeInsets.only(top: 8),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: Spotlight(
        id: 'editor-show-formatted',
        child: TextButton.icon(
          key: const ValueKey('show-formatted'),
          onPressed: () => _setFormat(TextFormats.markdown),
          icon: besideWords(
            context,
            Icon(textFormatIcon(TextFormats.markdown)),
          ),
          label: ActionWords(
            textFormatIcon(TextFormats.markdown),
            Text(t.showAsFormattedText),
          ),
        ),
      ),
    ),
  );

  /// The "From …" badge's menu at the finger [at]: Remove “From [name]”,
  /// which removes it (#164) without asking; the announcement at the top
  /// undoes it (#268).
  Future<void> _removePackFrom(String name, Offset at) async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final remove = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          key: const ValueKey('remove-pack-from'),
          value: true,
          child: ActionRow(
            icon: const Icon(Icons.delete_outline),
            words: Text(context.t.removePackFrom(name)),
          ),
        ),
      ],
    );
    if (remove != true || !mounted) return;
    removePackFrom(context, widget.notes.store, widget.noteId);
    setState(() {});
  }

  /// The row of badges under the text (#160): each setting of the Note
  /// as its icon and its value, an icon for a fixed set of values, short
  /// text otherwise (#192), a tap opening its small editor; a setting
  /// that does not apply has none. The kind comes first, in words (#310);
  /// "+" leads the Add group at the page's end (obf-1073).
  Widget _badges(
    PlacedNote placed,
    DateFormat when,
    String place,
    Color? colour,
  ) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final (:note, :area, :changes, :schedules, topic: _, amends: _, author: _) =
        placed;
    final ticks = _showsTicks;
    return Wrap(
      key: const ValueKey('note-badges'),
      spacing: 8,
      runSpacing: 8,
      children: [
        // Every Note has a kind (#188), first and in words (#310), with ▾
        // while there is another to change it to; else it only shows it.
        Spotlight(
          id: 'editor-kind',
          child: SettingBadge(
            key: const ValueKey('badge-kind'),
            setting: t.badgeKind,
            icon: kindBadgeIcon,
            value: kindName(t, _kind),
            dropDown: true,
            onTap: _kinds.isEmpty ? null : (_) => _editKind(),
          ),
        ),
        SettingBadge(
          key: const ValueKey('badge-importance'),
          setting: t.importance,
          icon: _importanceIcon,
          value: switch (note.importance) {
            Importance.unimportant => t.importanceUnimportant,
            Importance.normal => t.importanceNormal,
            Importance.important => t.importanceImportant,
          },
          valueIcon: importanceIcon(note.importance),
          onTap: changes ? (_) => _editImportance() : null,
        ),
        // Area and Topic in one: File into… picks both at once.
        Spotlight(
          id: 'editor-place',
          child: SettingBadge(
            key: const ValueKey('badge-place'),
            setting: t.badgePlace,
            icon: _placeIcon,
            iconColour: colour,
            value: place,
            onTap: changes ? (_) => _file() : null,
          ),
        ),
        SettingBadge(
          key: const ValueKey('badge-captured'),
          setting: t.capturedHeading,
          icon: Icons.schedule,
          value: when.format(note.context.captured.toLocal()),
          onTap: (_) => _showCaptured(when),
        ),
        // Who the Pack it came from is from, until removed (#164).
        if (widget.notes.store.packFrom(note.id) case final from?)
          SettingBadge(
            key: const ValueKey('badge-pack-from'),
            setting: t.packTitle,
            icon: Icons.redeem_outlined,
            value: t.packFrom(profileDisplayName(t, from.name)),
            onTap: changes
                ? (at) => _removePackFrom(profileDisplayName(t, from.name), at)
                : null,
          ),
        for (final routine in _routines)
          SettingBadge(
            key: ValueKey('badge-routine-${routine.id}'),
            setting: routine.isReminder ? t.reminder : t.routine,
            icon: routine.isReminder
                ? Icons.notifications_outlined
                : Icons.repeat,
            value: scheduleText(t, locale, routine.schedule),
            onTap: (_) => _openRoutine(routine),
          ),
        for (final routine in _newerRoutines)
          SettingBadge(
            key: ValueKey('newer-${routine.id}'),
            setting: t.routine,
            icon: Icons.repeat,
            value: t.newerVersionNeeded,
          ),
        // Its open Frog, or one eaten today or yesterday (#259); in
        // Advanced, where Frogs are made (#197), the badge also when it has
        // none, to make one (obf-1327).
        if (_frog case final frog?)
          _frogBadge(frog, makes: schedules)
        else if (widget.notes.store.advanced && schedules && !note.isTrashed)
          SettingBadge(
            key: const ValueKey('badge-frog'),
            setting: t.frog,
            iconWidget: const FrogIcon(size: 18),
            value: t.settingOff,
            valueIcon: switchIcon(false),
            // One tap makes the Frog (obf-1347); the badge's menu takes
            // it off again.
            onTap: (_) => unawaited(_spawn(Spawn.frog)),
          ),
        // A Plain Note's text is plain, formatted or code (#213).
        if (_kind == NoteKind.plain && note.textEditable)
          _codeLanguageSpot(
            note,
            changes,
            SettingBadge(
              key: const ValueKey('badge-format'),
              setting: t.badgeTextFormat,
              icon: textFormatBadgeIcon,
              value: textFormatName(t, note.textFormat),
              valueIcon: textFormatIcon(note.textFormat),
              onTap: changes ? (_) => _editFormat() : null,
            ),
          ),
        // A Session's rule and weekdays' counts (#191).
        if (_setup case final setup?)
          ...sessionBadges(
            context,
            widget.notes.store,
            setup,
            changes: _setsUp,
            onChanged: _reload,
          ),
        if (_onAgenda case final agenda?)
          SettingBadge(
            key: const ValueKey('badge-agenda'),
            setting: t.checklistShowOnAgenda,
            icon: Icons.today_outlined,
            value: switch (agenda.shows) {
              ListOnAgenda.off => t.settingOff,
              ListOnAgenda.count => t.shoppingOnAgendaCount,
              ListOnAgenda.lines => t.shoppingOnAgendaLines,
            },
            valueIcon: listOnAgendaIcon(agenda.shows),
            onTap: (_) => _editOnAgenda(agenda),
          ),
        // What a Shopping List's new Lines get (obf-1358).
        if (_newReappear case (:final reappear, changes: final sets))
          SettingBadge(
            key: const ValueKey('badge-new-reappear'),
            setting: t.shoppingNewLinesReappear,
            icon: reappearIcon,
            value: reappearWords(t, reappear),
            onTap: sets ? (_) => _editNewReappear() : null,
          ),
        if (_hasBoxes)
          SettingBadge(
            key: const ValueKey('badge-ticks'),
            setting: t.boxShowTicks,
            icon: Icons.history_toggle_off,
            value: ticks ? t.settingOn : t.settingOff,
            valueIcon: switchIcon(ticks),
            // One tap switches it (obf-1347).
            onTap: (_) => _toggleTicks(),
          ),
        // Off in a Shared Area, where it is not offered (#267).
        if (_hiddenFromAi case (:final on, :final toggle))
          SettingBadge(
            key: const ValueKey('badge-hidden-from-ai'),
            setting: t.hiddenFromAi,
            icon: hiddenFromAiIcon,
            value: on
                ? t.settingOn
                : _hiddenByOther
                ? t.hiddenFromAiByArea
                : t.settingOff,
            valueIcon: switchIcon(on),
            onTap: (_) => _toggleHiddenFromAi(toggle),
          ),
        // Not offered for a Note in the trash (obf-1208).
        if (_star case (:final on, :final toggle))
          Spotlight(
            id: 'editor-favourite',
            child: SettingBadge(
              key: const ValueKey('badge-favourite'),
              setting: t.favourite,
              icon: Icons.star_border,
              value: on ? t.settingOn : t.settingOff,
              valueIcon: switchIcon(on),
              onTap: (_) => toggle(),
            ),
          ),
      ],
    );
  }

  /// The Note's actions in three of the four groups the desktop's Note
  /// dialog has (obf-1073), on the bar at the page's bottom after This
  /// Note (obf-1239): **Add**, "+" with Remind me…, Voice, Photo,
  /// Gallery, Paste, Attach a file, Add a part and Relate to…;
  /// **Share**, Send to a person, Share to an app, Export as Pack… and
  /// Export as AXT file…; **Tidy**, Merge into…, Add to a Shopping List
  /// and Move to trash. A group with nothing this Device may do shows
  /// nothing.
  List<_EditorGroup> _groups(
    AppLocalizations t,
    PlacedNote placed,
    Note note,
    bool editable,
  ) {
    final (
      :changes,
      :schedules,
      amends: _,
      note: _,
      area: _,
      topic: _,
      author: _,
    ) = placed;
    final photos = PhotoScope.of(context);
    return [
      ?_group(
        'add',
        t.add,
        Icons.add,
        [
          ('editor-remind', schedules),
          ('editor-add-part', _amends && !widget.made),
          ('editor-relate', _relates),
        ],
        [
          // In a Shared Area only a Manager sets them up (ADR 0013).
          if (schedules) Spotlight(id: 'editor-remind', child: _addButton(t)),
          if (changes) ...[
            // What the quick note offered before (#352).
            if (VoiceScope.of(context).available)
              _groupButton(
                key: const ValueKey('editor-voice'),
                label: t.voice,
                onPressed: () => unawaited(_record()),
                icon: Icons.mic_none,
              ),
            if (photos.available)
              _groupButton(
                key: const ValueKey('editor-photo'),
                label: t.photo,
                onPressed: () => unawaited(_takePhoto()),
                icon: Icons.photo_camera_outlined,
              ),
            if (photos.pickable)
              _groupButton(
                key: const ValueKey('editor-gallery'),
                label: t.gallery,
                onPressed: () => unawaited(_pickPhotos()),
                icon: Icons.photo_library_outlined,
              ),
            if (photos.pasteable && editable)
              _groupButton(
                key: const ValueKey('editor-paste'),
                label: t.paste,
                onPressed: () => unawaited(_paste()),
                icon: Icons.content_paste_go_outlined,
              ),
            if (FileScope.of(context).pickable)
              _groupButton(
                key: const ValueKey('attach-file'),
                label: t.attachFile,
                onPressed: () => unawaited(_attachFile()),
                icon: Icons.attach_file,
              ),
          ],
          // Opens the Amend box, only when asked (obf-1072); in a Shared
          // Area also for a Member, who changes only their own Notes
          // (ADR 0013).
          if (_amends && !widget.made)
            Spotlight(
              id: 'editor-add-part',
              child: _groupButton(
                key: const ValueKey('editor-add-part'),
                label: t.addAPart,
                onPressed: () => unawaited(_amend()),
                icon: Icons.playlist_add,
              ),
            ),
          if (_relates)
            Spotlight(
              id: 'editor-relate',
              child: _groupButton(
                key: const ValueKey('editor-relate'),
                label: t.relateTo,
                onPressed: () => unawaited(_relate()),
                icon: Icons.hub_outlined,
              ),
            ),
        ],
      ),
      ?_group('share', t.share, Icons.share_outlined, const [], [
        _groupButton(
          key: const ValueKey('send-note-file'),
          label: t.sendToPerson,
          onPressed: () {
            _saveText();
            unawaited(sendNoteFile(context, widget.notes.store, widget.noteId));
          },
          icon: Icons.send_outlined,
        ),
        _groupButton(
          key: const ValueKey('share-note'),
          label: t.shareToApp,
          onPressed: () {
            _saveText();
            unawaited(shareNoteToApp(context, widget.notes, widget.noteId));
          },
          icon: Icons.share_outlined,
        ),
        _groupButton(
          key: const ValueKey('pack-note'),
          label: t.exportAsPack,
          onPressed: () {
            _saveText();
            unawaited(exportPack(context, widget.notes.store, widget.noteId));
          },
          icon: Icons.redeem_outlined,
        ),
        // A Person into the phone's contacts, a new contact each time
        // (obf-1242).
        if (_kind == NoteKind.person && ContactsScope.of(context).available)
          _groupButton(
            key: const ValueKey('editor-write-to-phone'),
            label: t.writeToPhone,
            onPressed: () {
              _saveText();
              unawaited(
                writeToPhone(context, widget.notes.store, [widget.noteId]),
              );
            },
            icon: Icons.install_mobile_outlined,
          ),
        _groupButton(
          key: const ValueKey('axt-note'),
          label: t.exportAsAxt,
          onPressed: () {
            _saveText();
            final store = widget.notes.store;
            unawaited(
              exportAxt(context, store, [
                widget.noteId,
              ], title: axtNoteTitle(store, widget.noteId)),
            );
          },
          icon: Icons.file_upload_outlined,
        ),
        _groupButton(
          key: const ValueKey('nearby-note'),
          label: t.nearbySend,
          onPressed: () {
            _saveText();
            unawaited(
              sendToNearby(context, widget.notes.store, [widget.noteId]),
            );
          },
          icon: Icons.send_to_mobile_outlined,
        ),
      ]),
      ?_group(
        'tidy',
        t.editorGroupTidy,
        Icons.cleaning_services_outlined,
        const [],
        [
          if (changes) ...[
            // A Tally or Session never merges (obf-1236).
            if (_merges)
              _groupButton(
                key: const ValueKey('editor-merge'),
                label: t.mergeInto,
                onPressed: _merge,
                icon: Icons.join_full_outlined,
              ),
            ?_shoppingAction(t, note, changes),
            _groupButton(
              key: const ValueKey('editor-trash'),
              label: t.moveToTrash,
              onPressed: _trash,
              icon: Icons.delete_outline,
              warns: true,
            ),
          ],
        ],
      ),
    ];
  }

  /// The group [name] of the bar (obf-1073, obf-1239) under its
  /// [heading] and [icon], its [children] side by side where they fit;
  /// [spots] the tips among them, each with whether it shows, which
  /// point at the group's fold while it is folded. None without
  /// children.
  _EditorGroup? _group(
    String name,
    String heading,
    IconData icon,
    List<(String, bool)> spots,
    List<Widget> children,
  ) => children.isEmpty
      ? null
      : (
          name: name,
          heading: heading,
          icon: icon,
          spots: spots,
          children: children,
        );

  /// The bar at the page's bottom (obf-1239), above the keyboard and what
  /// rides on it: [groups] as tabs (obf-1286), one row with each one's
  /// icon and name, a tap choosing one and showing only its buttons
  /// under the row, another tap on it folding it; they move on their own
  /// at most a third of the [room] the page has high.
  Widget _groupsBar(List<_EditorGroup> groups, double room) {
    // In a short room with the keyboard open, as a phone held sideways,
    // the bar gives the text its place until the keyboard closes.
    final typing = View.of(context).viewInsets.bottom > 0;
    if (groups.isEmpty || (typing && room < shortRoom)) {
      return const SizedBox.shrink();
    }
    final high = room / 3;
    final scheme = Theme.of(context).colorScheme;
    // One that this Note does not show leaves the row folded.
    final chosen = groups.where((g) => g.name == _chosenGroup).firstOrNull;
    return ValueListenableBuilder<double>(
      valueListenable: TwoRowTextField.riding,
      builder: (context, riding, bar) => Padding(
        padding: EdgeInsets.only(bottom: riding),
        child: bar,
      ),
      child: Material(
        key: const ValueKey('editor-groups'),
        color: scheme.surfaceContainer,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(height: 1),
              Row(
                children: [
                  for (final group in groups)
                    Expanded(child: _fold(group, group == chosen)),
                ],
              ),
              if (chosen != null)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: high),
                  child: SingleChildScrollView(
                    key: const ValueKey('editor-groups-open'),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: KeyedSubtree(
                      key: ValueKey('editor-group-${chosen.name}'),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: chosen.children,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The tab of [group] on the bar (obf-1286), its icon over its name in
  /// the accent's colour, on the accent's tint while [open], chosen; a
  /// tap chooses or folds it. Not chosen, the tips of what it holds point
  /// at it.
  Widget _fold(_EditorGroup group, bool open) {
    final scheme = Theme.of(context).colorScheme;
    final Widget fold = Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        key: ValueKey('editor-fold-${group.name}'),
        onTap: () => _toggleGroup(group.name),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: open ? scheme.primary.withValues(alpha: 0.12) : null,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                group.icon,
                size: Pictograms.of(context)
                    ? pictogramSize * LookScale.of(context)
                    : 22,
                color: scheme.primary,
              ),
              const SizedBox(height: 2),
              Text(
                group.heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: scheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
    if (open) return fold;
    return group.spots.reversed.fold(
      fold,
      (child, spot) => Spotlight(id: spot.$1, on: spot.$2, child: child),
    );
  }

  /// A compact button of a group (obf-1073), its icon and its words;
  /// [warns] fills it on the error colour, as Delete (obf-1099).
  Widget _groupButton({
    required Key key,
    required String label,
    required VoidCallback? onPressed,
    required IconData icon,
    bool warns = false,
  }) => warns
      ? DestructiveButton(
          key: key,
          onPressed: onPressed,
          icon: besideWords(context, Icon(icon, size: 18)),
          child: ActionWords(icon, Text(label)),
        )
      : OutlinedButton.icon(
          key: key,
          onPressed: onPressed,
          icon: besideWords(context, Icon(icon, size: 18)),
          label: ActionWords(icon, Text(label)),
        );

  /// The text format badge [badge], with the tip of the code language
  /// (obf-1043) while its format dialog offers one: a Code text this
  /// Device may change.
  Widget _codeLanguageSpot(Note note, bool changes, Widget badge) =>
      changes && note.textFormat == TextFormats.code
      ? Spotlight(id: 'editor-code-language', child: badge)
      : badge;

  /// The Frog's badge (#259): the frog, then Open, or Eaten today or
  /// yesterday; a tap offers what this Device may do to it, and for one
  /// eaten a new Frog in Advanced when it [makes] them (obf-1327).
  Widget _frogBadge(Frog frog, {required bool makes}) {
    final t = context.t;
    final store = widget.notes.store;
    final eats = !frog.isDone && store.mayCheckOff(frog.id);
    final removes = store.mayManage(store.areaOf(frog.id));
    final anew = frog.isDone && makes && store.advanced;
    final done = frog.done;
    return SettingBadge(
      key: const ValueKey('badge-frog'),
      setting: t.frog,
      iconWidget: const FrogIcon(size: 18),
      value: done == null
          ? t.frogOpen
          : Day.today(done, deviceWallClock) ==
                Day.today(store.clock(), deviceWallClock)
          ? t.frogEatenToday
          : t.frogEatenYesterday,
      onTap: eats || removes || anew
          ? (at) =>
                _frogMenu(frog, at, eats: eats, removes: removes, anew: anew)
          : null,
    );
  }

  /// The Frog badge's menu at the finger [at]: Eat now while it is open
  /// and this Device may check it off, Move to trash for who may
  /// manage it (ADR 0013), which the announcement at the top undoes, as
  /// in the Frog view (#268); a new Frog for one eaten, when [anew]
  /// (obf-1327).
  Future<void> _frogMenu(
    Frog frog,
    Offset at, {
    required bool eats,
    required bool removes,
    required bool anew,
  }) async {
    final t = context.t;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final picked = await showMenu<bool?>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        if (anew)
          PopupMenuItem(
            key: const ValueKey('frog-new'),
            value: null,
            onTap: () => _spawn(Spawn.frog),
            child: ActionRow(icon: const FrogIcon(), words: Text(t.newFrog)),
          ),
        if (eats)
          PopupMenuItem(
            key: const ValueKey('frog-eat-now'),
            value: true,
            child: ActionRow(
              icon: const Icon(Icons.check_circle_outline),
              words: Text(t.frogEatNow),
            ),
          ),
        if (removes)
          PopupMenuItem(
            key: const ValueKey('frog-remove'),
            value: false,
            child: ActionRow(
              icon: const Icon(Icons.delete_outline),
              words: Text(t.moveToTrash),
            ),
          ),
      ],
    );
    if (!mounted || picked == null) return;
    _saveText();
    if (picked) {
      _frogs.markDone(frog.id);
    } else if (!trashFrog(context, _frogs, frog)) {
      return;
    }
    _reload();
  }

  Future<void> _file() async {
    final note = _placed?.note;
    if (note == null) return;
    _saveText();
    final before = _sortingBefore();
    final store = widget.notes.store;
    final marked = store.hiddenFromAiBy(widget.noteId);
    if (await fileNote(context, widget.notes, widget.places, note)) {
      if (!mounted) return;
      final was = note.place;
      final now = widget.notes.byId(widget.noteId)?.place;
      // The marks Hidden from AI that "Show to the AI" took off to file
      // it into a Shared Area (#267): Undo puts them back once the Note
      // is out of it again, Redo takes them off again first.
      final shown = [
        for (final mark in marked)
          if (!store.isMarkedHiddenFromAi(mark)) mark,
      ];
      if (was != now) {
        _history.record(
          undo: () {
            _putPlace(was);
            if (widget.notes.byId(widget.noteId)?.place != was) return;
            for (final mark in shown) {
              if (store.mayHideFromAi(mark)) store.setHiddenFromAi(mark, true);
            }
          },
          redo: () {
            for (final mark in shown) {
              store.setHiddenFromAi(mark, false);
            }
            _putPlace(now);
          },
        );
      }
      if (_movedOn(before)) return;
      _reload();
    }
  }

  /// Files the Note into [place] again, or none for Unsorted, where this
  /// Device may (obf-1051).
  void _putPlace(String? place) {
    final notes = widget.notes;
    final id = widget.noteId;
    if (notes.byId(id)?.place == place || !notes.store.mayChange(id)) return;
    if (place == null) {
      if (notes.mayUnfile(id)) notes.unfile(id);
    } else if (widget.places.isPlace(place)) {
      notes.file(id, place);
    }
  }

  /// The order of the Unsorted Notes [NoteEditorScreen.sorting] shows as
  /// a step that may sort the Note begins (#313).
  List<String> _sortingBefore() => [
    for (final note in widget.sorting?.call() ?? const <Note>[]) note.id,
  ];

  /// After a step that may have sorted the Note (#313): opened from
  /// Unsorted, Unsorted as the step began and no longer, nor in the
  /// trash, the editor shows the next Unsorted Note of the list in its
  /// place; with none left the Agenda, and with only some the list's
  /// filter hides the list again. Whether it went.
  bool _movedOn(List<String> before) {
    final sorting = widget.sorting;
    if (sorting == null || !mounted || !before.contains(widget.noteId)) {
      return false;
    }
    final note = widget.notes.byId(widget.noteId);
    if (note == null || note.isTrashed || note.isUnsorted) return false;
    final navigator = Navigator.of(context);
    final next = nextUnsorted(before, sorting(), widget.noteId);
    if (next != null) {
      unawaited(
        navigator.pushReplacement(
          noteRoute(
            context,
            (_) => NoteEditorScreen(
              notes: widget.notes,
              places: widget.places,
              drafts: widget.drafts,
              noteId: next.id,
              sorting: sorting,
            ),
          ),
        ),
      );
    } else if (widget.notes.unsortedCount() == 0) {
      showAgendaSorted(context);
    } else {
      navigator.pop();
    }
    return true;
  }

  Future<void> _amend() async {
    _saveText();
    final added = await amendNote(
      context,
      widget.notes,
      widget.noteId,
      attached: () {
        if (mounted) _reload();
      },
    );
    if (!mounted || !added) return;
    _reload();
  }

  /// Spawns [spawn] from the Note, through the same flow as the card's
  /// menu.
  Future<void> _spawn(Spawn spawn) async {
    final note = _placed?.note;
    if (note == null) return;
    _saveText();
    final before = _sortingBefore();
    await spawnFromNote(
      context,
      widget.notes,
      widget.places,
      note,
      spawn: spawn,
    );
    if (!mounted || _movedOn(before)) return;
    final named = _named;
    _reload();
    // Spawning a Session makes a plain Note one (#191).
    if (named != (_kind != NoteKind.plain)) _show();
  }

  Future<void> _openRoutine(Routine routine) async {
    _saveText();
    await openRoutine(context, widget.notes, widget.places, routine);
    if (!mounted) return;
    _reload();
  }

  /// What the calendar button offers: the Note on its own at a time the
  /// calendar app lets the user pick, each event of its Routines and
  /// Reminders, and all of those as one calendar file.
  List<CalendarChoice> _calendarChoices() {
    final note = _placed?.note;
    if (note == null) return const [];
    final (:add, :file) = noteCalendar(
      context,
      _routineBook,
      note,
      text: TextBoxes.strip(_typedText),
    );
    return [...add, ?file];
  }

  /// Removes the photo ([photo]) or recording [hash] of the Note or
  /// Section [id] after asking once; the text read out of it stays in
  /// the text (obf-1234).
  Future<void> _removeMedia(String id, String hash, bool photo) async {
    _saveText();
    final removed = await removeMedia(
      context,
      widget.notes,
      id,
      hash,
      photo: photo,
    );
    if (mounted && removed) _reload();
  }

  /// The button under the photo ([photo]) or recording [hash] of the
  /// Note or Section [id] that removes it; none when it may not go.
  List<Widget> _removeButton(String id, String hash, {required bool photo}) {
    if (!_removable.contains((id, hash))) return const [];
    final t = context.t;
    return [
      _groupButton(
        key: ValueKey('remove:$hash'),
        label: photo ? t.removePhotoKeepText : t.removeRecording,
        onPressed: () => _removeMedia(id, hash, photo),
        icon: Icons.delete_outline,
        warns: true,
      ),
    ];
  }

  /// The actions under a photo, recording or file (obf-1107): side by side where they fit, wrapping, as a group's
  /// buttons; none without [buttons].
  List<Widget> _actionRow(List<Widget> buttons) => buttons.isEmpty
      ? const []
      : [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
          ),
        ];

  /// The texts of the Note and of its Sections as stored, by id.
  Map<String, String> _storedTexts() => {
    if (widget.notes.byId(widget.noteId) case final note?) note.id: note.text,
    for (final section in widget.notes.sections(widget.noteId))
      section.id: section.text,
  };

  /// Takes what changed in the stored texts since [before] as a step for
  /// Undo (obf-1051), such as a text History brought back: Undo writes the earlier ones as new edits.
  void _recordStored(Map<String, String> before) {
    final after = _storedTexts();
    final was = <String, String>{};
    final now = <String, String>{};
    for (final MapEntry(key: id, value: text) in after.entries) {
      if (before[id] case final old? when old != text) {
        was[id] = old;
        now[id] = text;
      }
    }
    if (was.isEmpty) return;
    _history.record(undo: () => _putStored(was), redo: () => _putStored(now));
  }

  /// Writes [texts], by the id of the Note or a Section, where this
  /// Device may, and shows them in the fields.
  void _putStored(Map<String, String> texts) {
    _saveText();
    final notes = widget.notes;
    for (final MapEntry(key: id, value: text) in texts.entries) {
      if (text.trim().isEmpty) continue;
      if (id == widget.noteId) {
        final note = notes.byId(id);
        if (note == null ||
            !note.textEditable ||
            note.text == text ||
            !notes.store.mayChange(id)) {
          continue;
        }
        notes.edit(id, text);
      } else if (notes.mayEditSection(id) && notes.section(id)?.text != text) {
        notes.editSection(id, text);
      }
    }
    setState(_load);
    _show();
    _takeSections();
  }

  /// The files of the Note or Section [id] (#267): each with Read the
  /// text again and Remove where this Device may. Their texts are in the
  /// text (obf-1234).
  List<Widget> _fileParts(
    String id,
    List<Attachment> files,
    Map<String, String> texts,
    List<String> removedTexts,
  ) {
    final t = context.t;
    Widget button(
      String key,
      String hash,
      IconData icon,
      String label,
      VoidCallback? run, {
      bool warns = false,
    }) => _groupButton(
      key: ValueKey('$key:$hash'),
      label: label,
      onPressed: run,
      icon: icon,
      warns: warns,
    );
    return [
      for (final file in files) ...[
        const SizedBox(height: 16),
        AttachmentRow(
          key: ValueKey('file:${file.hash}'),
          file: file,
          noteId: id,
          onLeft: _fileLeft,
        ),
        AttachmentTextLater(
          file: file,
          noteId: id,
          read: attachmentRead(texts, removedTexts, file.hash),
        ),
        ..._actionRow([
          if (_fileReadable.contains((id, file.hash)))
            button(
              'again',
              file.hash,
              Icons.refresh,
              t.readTextAgain,
              _remaking.contains((id, file.hash))
                  ? null
                  : () => _readFileAgain(id, file.hash),
            ),
          if (_fileRemovable.contains((id, file.hash)))
            button(
              'remove',
              file.hash,
              Icons.delete_outline,
              t.removeFileKeepText,
              () async {
                _saveText();
                final gone = await removeAttachment(
                  context,
                  widget.notes,
                  id,
                  file.hash,
                );
                if (mounted && gone) _reload();
              },
              warns: true,
            ),
        ]),
      ],
    ];
  }

  /// A file went to another Note by its row's menu (obf-1404): what is
  /// typed is kept, and its row goes.
  void _fileLeft() {
    if (!mounted) return;
    _saveText();
    _reload();
  }

  /// Reads the file [hash] of the Note or Section [id] again (#267).
  Future<void> _readFileAgain(String id, String hash) async {
    _saveText();
    setState(() => _remaking.add((id, hash)));
    await readAttachmentAgain(context, id, hash);
    if (!mounted) return;
    setState(() {
      _remaking.remove((id, hash));
      _load();
    });
  }

  /// Picks files with the system's file picker and attaches them to the
  /// Note (#267); one that cannot be is said at the top.
  Future<void> _attachFile() async {
    _saveText();
    final t = context.t;
    final announcements = AnnouncementsScope.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final files = FileScope.of(context);
    final picked = await files.pickFiles();
    if (picked.isEmpty) return;
    final read = await readPickedFiles(files, picked, widget.notes.store);
    announceNotAttached(t, announcements, navigator, read);
    // Written also when the editor was left meanwhile: nothing is lost.
    attachFiles(widget.notes, widget.noteId, read.files);
    if (mounted) _reload();
  }

  /// The photos the text in the field places now (obf-1183).
  void _placedChanged() {
    final text = _text.text;
    final placed = _text.markdown ? placedPhotos(text) : const <String>[];
    if (listEquals(placed, _placedPhotos.value)) return;
    _placedPhotos.value = placed;
  }

  /// Whether to offer "Show as formatted text" for the text as typed now
  /// ([_offersFormatting]): where the format badge may change it, a
  /// Plain Note's whole text in the field, not formatted while typing.
  void _formattingChanged() {
    final placed = _placed;
    final note = placed?.note;
    _offersFormatting.value =
        placed != null &&
        note != null &&
        placed.changes &&
        note.textEditable &&
        _kind == NoteKind.plain &&
        !_named &&
        !_text.markdown &&
        ExtractedText.offersFormatting(note.textFormat, _text.text);
  }

  /// What the format bar's Image places (obf-1183), asked at [at], the
  /// finger: one of the Note's photos beside its text, or a photo taken
  /// or pictures picked into the Note first, as the editor's Photo and
  /// Gallery add them. A photo taken is kept also when the editor was
  /// left meanwhile; it is placed only while it is open.
  Future<List<String>> _imagesToPlace(Offset at) async {
    final note = _placed?.note;
    if (note == null) return const [];
    final platform = PhotoScope.of(context);
    final format = _text.markdown ? TextFormats.markdown : TextFormats.plain;
    final picked = await pickTextImage(
      context,
      at,
      beside: photosBesideText(format, _text.text, note.photos),
      take: platform.available,
      pick: platform.pickable,
    );
    if (picked == null) return const [];
    if (picked.photo case final photo?) return [photo];
    final bytes = switch (picked.source) {
      NewTextImage.take => [?await platform.takePhoto()],
      NewTextImage.pick => await platform.pickPhotos(),
      null => const <Uint8List>[],
    };
    // Written also when the editor was left meanwhile: nothing is lost.
    final added = [
      for (final photo in bytes) widget.notes.addPhoto(widget.noteId, photo),
    ];
    if (mounted && added.isNotEmpty) _reload();
    return added;
  }

  /// Takes a photo with the camera into the Note (#352), as the quick
  /// note's Photo did; closing the camera changes nothing.
  Future<void> _takePhoto() async {
    _saveText();
    final bytes = await PhotoScope.of(context).takePhoto();
    if (bytes == null) return;
    // Written also when the editor was left meanwhile: nothing is lost.
    widget.notes.addPhoto(widget.noteId, bytes);
    if (mounted) _reload();
  }

  /// Picks pictures with the system's picker into the Note (#352),
  /// several at once; picking none changes nothing.
  Future<void> _pickPhotos() async {
    _saveText();
    final picked = await PhotoScope.of(context).pickPhotos();
    if (picked.isEmpty) return;
    for (final bytes in picked) {
      widget.notes.addPhoto(widget.noteId, bytes);
    }
    if (mounted) _reload();
  }

  /// Reads the clipboard, only on this tap (#352): its text goes into the
  /// text at the cursor, its pictures into the Note as photos, and a
  /// clipboard with neither is said in a line above the text.
  Future<void> _paste() async {
    final pasted = await PhotoScope.of(context).takeClipboard();
    if (!mounted) return;
    if (pasted == null) {
      _pasteEmpty.value = true;
      return;
    }
    if (pasted.text.trim().isNotEmpty) insertAtCursor(_text, pasted.text);
    _saveText();
    for (final bytes in pasted.photos) {
      widget.notes.addPhoto(widget.noteId, bytes);
    }
    _reload();
  }

  /// Records a voice recording into the Note (#352) on a page with the
  /// big stop button, as the quick note's Voice did ([recordInto]).
  Future<void> _record() async {
    _saveText();
    await recordInto(context, widget.notes, widget.noteId);
    if (mounted) _reload();
  }

  /// Reads the Shopping Lists the Note's lines could go into.
  void _readShopping() => _toShopping = [
    for (final list in shoppingListsToAddTo(widget.notes.store, _lock))
      if (list.id != widget.noteId) list,
  ];

  /// "Add to a Shopping List" (#124, #352), as the quick note offered it:
  /// for a plain Note this Device may change, in the lists, with no
  /// photo or file, which no Line holds, no Section and nothing spawned
  /// from it, while there is a list to add to. With one list it names it,
  /// "Add to Weekly", and adds at once (#276).
  Widget? _shoppingAction(AppLocalizations t, Note note, bool changes) {
    final lists = _toShopping;
    if (!changes ||
        lists.isEmpty ||
        _kind != NoteKind.plain ||
        !note.textEditable ||
        note.isTrashed ||
        note.isMerged ||
        note.spawned ||
        note.photos.isNotEmpty ||
        note.attachments.isNotEmpty ||
        _sections.isNotEmpty) {
      return null;
    }
    final only = lists.length == 1 ? lists.single : null;
    return _groupButton(
      key: const ValueKey('add-to-shopping'),
      label: only == null
          ? t.addToShoppingList
          : t.addToNamedShoppingList(shoppingTitle(t, only)),
      onPressed: () => unawaited(_addToShopping(only?.id)),
      icon: Icons.add_shopping_cart,
    );
  }

  /// Makes each line of the Note's text a Line of the Shopping List
  /// [listId], or of the one picked when it is null, and the Note goes
  /// (#124); a Note with a recording stays on the list as a Section,
  /// the items said in its Transcript added as Lines (#311). The editor
  /// then closes, or opened from Unsorted moves on (#313). What cannot go
  /// stays the Note, said at the top.
  Future<void> _addToShopping(String? listId) async {
    _saveText();
    final store = widget.notes.store;
    final picked =
        listId ??
        await Navigator.of(context).push(
          MaterialPageRoute<String>(
            builder: (_) => ShoppingPickScreen(store: store),
          ),
        );
    if (!mounted || picked == null) return;
    _saveText();
    final notes = widget.notes;
    final before = _sortingBefore();
    var added = false;
    if (notes.byId(widget.noteId)?.recordings.isNotEmpty ?? false) {
      try {
        ShoppingLists(store)
            .addVoiceCapture(picked, widget.noteId, deviceWallClock);
        added = true;
      } on StateError {
        // The list can no longer be added to: the Note stays.
      } on ArgumentError {
        // The same.
      } on HiddenFromAiRefused {
        // Hidden from AI, it goes into no Shared Area (#267).
      }
    } else {
      added = pourIntoShopping(notes, widget.noteId, picked) == true;
    }
    if (!added) {
      final t = context.t;
      announceFailure(
        context,
        t.captureShoppingGone,
        title: t.captureShoppingNotAddedTitle,
        cause: t.captureShoppingGoneCause,
        fix: t.captureShoppingKeptFix,
        details: 'editor into a Shopping List: the Note could not go there',
      );
      _reload();
      return;
    }
    // The list used last goes to the top of the pick (#276).
    store.lastShoppingList = picked;
    if (_movedOn(before)) return;
    Navigator.of(context).pop();
  }

  /// Reads the photo ([photo]) or transcribes the recording [hash] of the
  /// Note or Section [id] again; a failure is announced at the top, also
  /// when the editor was left meanwhile.
  Future<void> _makeAgain(String id, String hash, bool photo) async {
    _saveText();
    final t = context.t;
    final announcements = AnnouncementsScope.of(context);
    final navigator = Navigator.of(context);
    final reader = PhotoReaderScope.of(context);
    final transcriber = SpeechScope.of(context)?.transcriber;
    // Its end marks the tap that began it once more (obf-1204).
    final tap = TapMarks.work(context);
    setState(() => _remaking.add((id, hash)));
    final made = photo
        ? await reader?.readAgain(id, hash) ?? false
        : await transcriber?.transcribeAgain(id, hash) ?? false;
    tap.done(failed: !made);
    if (mounted) {
      setState(() {
        _remaking.remove((id, hash));
        _load();
      });
    }
    if (made || announcements == null) return;
    announcements.announce(
      photo ? t.readTextAgainFailed : t.transcribeAgainFailed,
      onTap: () => unawaited(
        showFailure(
          navigator.context,
          title: photo
              ? t.readTextAgainFailedTitle
              : t.transcribeAgainFailedTitle,
          cause: photo
              ? t.readTextAgainFailedCause
              : t.transcribeAgainFailedCause,
          fix: t.generatedTextAgainFix,
          details: photo
              ? 'read again: no Photo Text'
              : 'transcribe again: no Transcript',
        ),
      ),
    );
  }

  /// The button under the photo ([photo]) or recording [hash] of the
  /// Note or Section [id], for [_actionRow], that reads its text out
  /// again into the text (obf-1234), while the file is here and an engine
  /// runs.
  List<Widget> _againButton(String id, String hash, {required bool photo}) {
    final t = context.t;
    // RustO is tried until it is known not to run; Whisper needs a model.
    final engine = photo
        ? switch (PhotoReaderScope.of(context)) {
            final reader? => reader.supported != false,
            null => false,
          }
        : SpeechScope.of(context)?.model.current != null;
    final remaking = _remaking.contains((id, hash));
    return [
      if (engine && _remakeable.contains((id, hash)))
        OutlinedButton.icon(
          key: ValueKey('again:$hash'),
          onPressed: remaking ? null : () => _makeAgain(id, hash, photo),
          icon: besideWords(
            context,
            remaking
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh, size: 18),
          ),
          label: ActionWords.drawn(
            remaking
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh, size: 18),
            Text(photo ? t.readTextAgain : t.transcribeAgain),
          ),
        ),
    ];
  }

  /// Merges the Note, with its text as typed, into the one picked; it
  /// then is a Section there and the editor closes, or opened from
  /// Unsorted moves on (#313).
  Future<void> _merge() async {
    final note = _placed?.note;
    if (note == null) return;
    _saveText();
    final before = _sortingBefore();
    // The editor names it Merge into… (#308).
    if (await mergeNote(
      context,
      widget.notes,
      widget.places,
      note,
      adding: false,
    )) {
      if (!mounted || _movedOn(before)) return;
      Navigator.of(context).pop();
    }
  }

  /// The toolbar's Split to own Note for the text [id], the Note's or a
  /// Section's, as its field holds [value] (obf-1236): while a part with
  /// words is marked, not all of it, in a text that may split.
  List<ContextMenuButtonItem> _splitItems(String id, TextEditingValue value) {
    final selection = value.selection;
    if (!_splits.contains(id) || !selection.isValid || selection.isCollapsed) {
      return const [];
    }
    final text = value.text;
    final marked = withoutIds(selection.textInside(text));
    final rest = withoutIds(
      selection.textBefore(text) + selection.textAfter(text),
    );
    if (marked.trim().isEmpty || rest.trim().isEmpty) return const [];
    return [
      ContextMenuButtonItem(
        label: context.t.splitToOwnNote,
        onPressed: () => _split(id),
      ),
    ];
  }

  /// Split to own Note (obf-1236): what is typed is saved, then the part
  /// marked in the field of the text [id] becomes a Note of its own, and
  /// the top says so with Open, which opens it, and Undo, which puts the
  /// text back and the new Note in the trash, one step as the editor's
  /// Undo also takes it.
  void _split(String id) {
    final field = id == widget.noteId ? _text : _sectionTexts[id];
    if (field == null) return;
    _saveText();
    final notes = widget.notes;
    String? stored() =>
        id == widget.noteId ? notes.byId(id)?.text : notes.section(id)?.text;
    final before = stored();
    // The field holds the stored text with the blanks typed around it;
    // saving kept the marked part marked.
    final value = field.value;
    final selection = value.selection;
    final typed = value.text;
    if (before == null ||
        !selection.isValid ||
        selection.isCollapsed ||
        typed.trim() != before) {
      return;
    }
    final lead = typed.length - typed.trimLeft().length;
    final start = (selection.start - lead).clamp(0, before.length);
    final end = (selection.end - lead).clamp(0, before.length);
    final Note made;
    try {
      made = notes.splitToOwnNote(id, start, end);
    } on ArgumentError {
      return;
    } on StateError {
      return;
    }
    final after = stored() ?? before;
    _showStored();
    final store = notes.store;
    final own = id == widget.noteId;
    final places = widget.places;
    // Writes [text] back and moves the new Note to the trash, or out of
    // it, in one batch; also once the editor is closed.
    void put(String text, {required bool trashed}) {
      if (mounted) _saveText();
      store.batch(() {
        if (own) {
          final note = notes.byId(id);
          if (note != null &&
              note.textEditable &&
              note.text != text &&
              store.mayChange(id)) {
            notes.edit(id, text);
          }
        } else if (notes.mayEditSection(id) &&
            notes.section(id)?.text != text) {
          notes.editSection(id, text);
        }
        final split = notes.byId(made.id);
        if (split == null || !store.mayChange(made.id)) return;
        if (trashed && !split.isTrashed) notes.trash(made.id);
        if (!trashed && split.isTrashed) notes.restore(made.id);
      });
      if (mounted) _showStored();
    }

    _history.record(
      undo: () => put(before, trashed: true),
      redo: () => put(after, trashed: false),
    );
    final t = context.t;
    final navigator = Navigator.of(context);
    AnnouncementsScope.of(context)?.offerUndo(
      t.splitDone,
      () => put(before, trashed: true),
      also: (
        t.splitOpen,
        () {
          final split = notes.byId(made.id);
          if (split == null || split.isTrashed || split.isMerged) return;
          final at = mounted ? context : navigator.context;
          if (!at.mounted) return;
          unawaited(openNote(at, notes, places, split));
        },
      ),
    );
  }

  /// Shows the Note and its Sections as stored, the Note's text and each
  /// Section's with a field taken into the fields as [_takeStored] does.
  void _showStored() {
    setState(_load);
    final note = _placed?.note;
    if (note != null && !_named) {
      _takeStored(_text, note.text);
      _noteTaken = note.text;
    }
    _takeSections();
  }

  /// The Section [section], the [i]th of the Note [note], as the Note's
  /// text reads on (#307): a tear line, its text, edited in place where
  /// this Device may (#183), its photos, recordings and files, and its
  /// meta line, in no box of its own.
  List<Widget> _sectionPart(
    int i,
    Section section,
    Note note,
    DateFormat when,
  ) {
    return [
      TearLine(key: ValueKey('tear:${section.id}')),
      if (!section.textEditable) ...[
        NewerFormatNote(key: ValueKey('newer:${section.id}')),
        const SizedBox(height: 8),
      ],
      // Edited in place as the Note's text, by the same people (#183);
      // otherwise selected and copied with a long press, a tap on a box
      // or tag still going to it.
      if (_sectionTexts[section.id] case final field?)
        TwoRowTextField(
          key: ValueKey('section-text:${section.id}'),
          controller: field,
          twoRows: _twoRows,
          boxes: true,
          bar: widget.notes.store.advanced,
          onBox: (start, at) => _tapBox(start, at, section: section.id),
          formats: true,
          onFormatted: () => setState(_saveText),
          // A paste from Word, Teams or a web page keeps its formats
          // (obf-1174).
          richPaste: true,
          selectionItems: (value) => _splitItems(section.id, value),
          style: Theme.of(context).textTheme.bodyLarge,
          // It sits where its text was read before.
          decoration: const InputDecoration(
            filled: false,
            border: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.zero,
          ),
        )
      else if (section.text.isNotEmpty)
        SelectionArea(
          onSelectionChanged: (content) =>
              _readSelected[section.id] = content?.plainText ?? '',
          // The toolbar above a selection, Copy and Search (obf-1055).
          contextMenuBuilder: (context, region) => selectionToolbar(
            context,
            anchors: region.contextMenuAnchors,
            system: region.contextMenuButtonItems,
            words: selectionWords(
              _readSelected[section.id] ?? '',
              TextFormats.plain,
            ),
            hide: region.hideToolbar,
            onSearch: _openFind,
          ),
          child: MarkedText(
            section.shownText,
            format: section.textFormat,
            style: Theme.of(context).textTheme.bodyLarge,
            boxes: section.boxes,
            source: section.text,
            // Coloured by its own language (obf-1236).
            language: section.codeLanguage,
            ticking: _sectionTicking[section.id],
            // What the find bar found in it (obf-1047).
            found: _findMarks[(section.id, FindingPart.text, '')],
            // A long press on a cell selects cells to copy (obf-1054).
            selectCells: true,
            photos: section.photos,
          ),
        ),
      for (final hash in section.photos) ...[
        const SizedBox(height: 8),
        // A photo placed in the text shows there (obf-1183); its buttons
        // stay here.
        if (_sectionBeside[section.id]?.contains(hash) ?? true)
          NotePhoto(
            key: ValueKey(hash),
            hash: hash,
            onTap: () => viewPhoto(context, hash),
          ),
        ..._actionRow([
          ..._againButton(section.id, hash, photo: true),
          ..._removeButton(section.id, hash, photo: true),
        ]),
      ],
      for (final hash in section.recordings) ...[
        const SizedBox(height: 8),
        RecordingButton(
          key: ValueKey(hash),
          hash: hash,
          noteId: widget.noteId,
          compact: false,
        ),
        Transcribing(
          key: ValueKey('transcript:$hash'),
          hash: hash,
          compact: false,
        ),
        ..._actionRow([
          ..._againButton(section.id, hash, photo: false),
          ..._removeButton(section.id, hash, photo: false),
        ]),
      ],
      // A merged Note's files travel with it (ADR 0047).
      ..._fileParts(
        section.id,
        section.attachments,
        section.attachmentTexts,
        section.removedAttachmentTexts,
      ),
      const SizedBox(height: 4),
      // Its details, each removable on its own, in the same dialog as the
      // Note's Captured badge (#170); a Plain Note's Section this Device
      // may edit has its own Text format button at its right (obf-1236).
      Row(
        children: [
          Expanded(
            child: CaptureLine.ofSection(
              section,
              key: ValueKey('captured-line:${section.id}'),
              when: when,
              after: i == 0 ? note.captured : _sections[i - 1].context.captured,
              onTap: () => _showCaptured(when, section: section.id),
            ),
          ),
          if (_kind == NoteKind.plain && _sectionTexts.containsKey(section.id))
            IconButton(
              key: ValueKey('section-format:${section.id}'),
              tooltip: context.t.sectionTextFormat,
              icon: ActionIcon(
                Icon(textFormatBadgeIcon),
                context.t.sectionTextFormat,
              ),
              onPressed: () => _editFormat(section: section.id),
            ),
          // Delete, and for a merged Note Undo Merge, where this Device
          // may change it (obf-1349).
          // Its tip points at the first Section's alone.
          if (!note.isTrashed && widget.notes.mayDeleteSection(section.id))
            i == 0
                ? Spotlight(
                    id: 'editor-section-more',
                    child: _sectionMenu(section),
                  )
                : _sectionMenu(section),
        ],
      ),
    ];
  }

  /// The ⋮ of the Section [section] (obf-1349): Delete, which moves an
  /// Amend's Section, or a merged Note, to the trash, and for a merged
  /// Note Undo Merge, which makes it a Note of its own again.
  Widget _sectionMenu(Section section) {
    final t = context.t;
    final merged = section.id.startsWith('note:');
    return PopupMenuButton<bool>(
      key: ValueKey('section-more:${section.id}'),
      tooltip: t.sectionMore,
      icon: ActionIcon(Icon(Icons.more_vert), t.sectionMore),
      onSelected: (unmerge) =>
          unmerge ? _unmergeSection(section) : _deleteSection(section),
      itemBuilder: (context) => [
        PopupMenuItem(
          key: ValueKey('section-delete:${section.id}'),
          value: false,
          child: ActionWords(Icons.delete_outline, Text(t.delete)),
        ),
        if (merged)
          PopupMenuItem(
            key: ValueKey('section-unmerge:${section.id}'),
            value: true,
            child: ActionWords(Icons.undo, Text(t.sectionUndoMerge)),
          ),
      ],
    );
  }

  /// Moves the Section [section] to the trash without asking, what is
  /// typed kept first (obf-1349): an Amend's Section on its own, a merged
  /// Note as the Note it is, its Merge undone. The announcement at the top
  /// undoes it, as for a Note (#268).
  void _deleteSection(Section section) {
    _saveText();
    final notes = widget.notes;
    final id = section.id;
    if (!notes.mayDeleteSection(id)) return;
    final store = notes.store;
    final void Function() undo;
    if (id.startsWith('note:')) {
      final into = notes.byId(id)?.mergedInto;
      if (into == null) return;
      final routines = Routines(store);
      routines.trashMergedNote(id);
      undo = () {
        routines.restoreMergedNote(id, into);
        if (mounted) _reload();
      };
    } else {
      notes.deleteSection(id);
      undo = () {
        // The Trash, a purge or a sync may have got there first.
        if (store.current(id, SectionKeys.trashed) == null) return;
        if (!store.mayChange(id)) return;
        notes.restoreSection(id);
        if (mounted) _reload();
      };
    }
    AnnouncementsScope.of(context)
        ?.offerUndo(context.t.undoSectionDeleted, undo);
    _reload();
  }

  /// Undoes the Merge of the merged Note shown as [section] (obf-1349),
  /// what is typed kept first: it is a Note of its own again, where it
  /// was filed. The announcement at the top merges it back.
  void _unmergeSection(Section section) {
    _saveText();
    final notes = widget.notes;
    final id = section.id;
    final into = notes.byId(id)?.mergedInto;
    if (into == null || !notes.mayUndoMerge(id)) return;
    notes.undoMerge(id);
    AnnouncementsScope.of(context)
        ?.offerUndo(context.t.undoSectionUnmerged, () {
          // A sync or another step may have got there first.
          if (notes.mayMergeInto(id, into)) notes.merge(id, into);
          if (mounted) _reload();
        });
    _reload();
  }

  /// The text of a Note of a kind (#188): its name as a heading, one line,
  /// and under it its description, small and weak, folded to one line
  /// while it is not edited; a tap unfolds it, and puts the cursor in it
  /// where this Device may change it ([editable]), else only shows it
  /// whole. An empty one that may change is "Add a description" on a
  /// Checklist, Shopping List or Tally (obf-1071), which opens its field
  /// until the cursor leaves it empty, and a field with its hint on a
  /// Session.
  Widget _nameAndDescription(Note note, {required bool editable}) {
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    final small = theme.textTheme.bodyMedium?.copyWith(color: weak);
    final description = _text.text;
    // A list's or Tally's empty one waits for "Add a description"
    // (obf-1071); a Session's is a field with its hint.
    final asked = _kind != NoteKind.session;
    final open =
        _descriptionOpen || (editable && description.isEmpty && !asked);
    final Widget shown;
    if (open) {
      shown = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TwoRowTextField(
              key: const ValueKey('note-description'),
              controller: _text,
              focusNode: _descriptionFocus,
              twoRows: _twoRows,
              readOnly: !editable,
              boxes: true,
              bar: widget.notes.store.advanced,
              onBox: _tapBox,
              formats: true,
              onFormatted: () => setState(_saveText),
              richPaste: true,
              onImage: _imagesToPlace,
              style: small,
              decoration: InputDecoration(
                filled: false,
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.only(bottom: 12),
                hintText: t.noteDescription,
              ),
            ),
          ),
          if (description.isNotEmpty)
            IconButton(
              key: const ValueKey('note-description-fold'),
              tooltip: t.noteDescriptionFold,
              visualDensity: VisualDensity.compact,
              onPressed: _foldDescription,
              icon: ActionIcon(
                Icon(Icons.expand_less, color: weak),
                t.noteDescriptionFold,
              ),
            ),
        ],
      );
    } else if (description.isEmpty && editable) {
      shown = Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('note-description-add'),
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            textStyle: theme.textTheme.bodyMedium,
          ),
          onPressed: _openDescription,
          icon: besideWords(context, const Icon(Icons.add)),
          label: ActionWords(Icons.add, Text(t.addADescription)),
        ),
      );
    } else if (description.isEmpty) {
      // Only read and empty: nothing to show.
      shown = const SizedBox(height: 12);
    } else {
      final visible = TextBoxes.strip(description);
      final (start, end) = NoteCard.firstLine(visible);
      shown = Semantics(
        key: const ValueKey('note-description-folded'),
        container: true,
        button: true,
        hint: t.noteDescriptionUnfold,
        child: InkWell(
          onTap: () => _openDescription(atEnd: true),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: MarkedText(
                    visible,
                    format: note.textFormat,
                    start: start,
                    end: end,
                    style: small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(Icons.expand_more, color: weak, size: 20),
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TwoRowTextField(
          key: const ValueKey('note-name'),
          controller: _name,
          twoRows: _twoRows,
          readOnly: !editable,
          boxes: true,
          bar: widget.notes.store.advanced,
          onBox: (start, at) => _tapBox(start, at, name: true),
          style: theme.textTheme.titleLarge,
          decoration: InputDecoration(
            filled: false,
            border: InputBorder.none,
            hintText: t.noteName,
          ),
        ),
        // A Login's fields come before its description (obf-1195).
        if (_kind == NoteKind.login)
          LoginSection(
            key: const ValueKey('login-fields'),
            notes: widget.notes,
            noteId: widget.noteId,
          ),
        shown,
        // A Person's fields come under its description (obf-1241).
        if (_kind == NoteKind.person) ...[
          PersonSection(
            key: const ValueKey('person-fields'),
            notes: widget.notes,
            noteId: widget.noteId,
            typed: _lines,
          ),
          // The bank accounts it holds under its fields (obf-1363).
          PersonBankAccounts(
            key: const ValueKey('person-bank-accounts-section'),
            notes: widget.notes,
            noteId: widget.noteId,
          ),
        ],
      ],
    );
  }

  /// Moves the Note to the trash as the card's Delete does, without
  /// asking, and closes the editor; the announcement at the top undoes it
  /// (#268).
  void _trash() {
    if (!deleteNote(context, widget.notes, widget.noteId)) return;
    Navigator.of(context).pop();
  }

  /// Checks off [open] from the line at the top (#215); with [trash] the
  /// Note goes to the trash with its one Reminder, and the editor closes.
  /// It closes too when the Done moved the Note there by the person's
  /// setting (#211).
  void _checkOff(OpenOccurrence open, {bool trash = false}) {
    final trashed = _routineBook.checkOff(open.routine.id, open.occurrence);
    if (!trash && !trashed) {
      _reload();
      return;
    }
    if (!trashed) _routineBook.trashNote(widget.noteId);
    Navigator.of(context).pop();
  }

  /// Answers [open] from the line at the top with a snooze, Skip or
  /// Tomorrow (#269); the latter two take it off the line.
  void _answer(OpenOccurrence open, OccurrenceAnswer answer) {
    answerOccurrence(
      context,
      _routineBook,
      AlarmSyncScope.of(context),
      open.routine.id,
      open.occurrence,
      answer,
    );
    _reload();
  }

  /// The lines at the top of the editor, above the name (#215): of each
  /// Occurrence the Note asks to check off "Due 15:00" or "Missed" with
  /// its day, and Done, Snooze while it is not Missed and Not today
  /// (#269); for a one-time Reminder, the Note's only one, also
  /// "Done and move to trash" where this Device may move the Note.
  List<Widget> _openLines(AppLocalizations t, bool changes) {
    final locale = Localizations.localeOf(context).toString();
    final today = Day.today(widget.notes.store.clock(), deviceWallClock);
    return [
      for (final open in _open)
        Padding(
          key: ValueKey('open-${open.routine.id}@${open.occurrence.key}'),
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(switch ((
                open.missed,
                occurrenceTime(t, locale, open.occurrence),
              )) {
                (true, final time) => t.occurrenceMissedAt(
                  '${dayText(locale, open.occurrence.day)} $time',
                ),
                (false, final time) when open.occurrence.day == today =>
                  t.occurrenceDue(time),
                (false, final time) => t.occurrenceDue(
                  '${dayText(locale, open.occurrence.day)} $time',
                ),
              }, style: Theme.of(context).textTheme.titleMedium),
              FilledButton(
                key: const ValueKey('open-done'),
                onPressed: () => _checkOff(open),
                child: ActionWords(Icons.check, Text(t.markDone)),
              ),
              // Snooze rings from now on: not for one Missed (#269).
              if (!open.missed)
                AnswerButton(
                  key: const ValueKey('open-snooze'),
                  icon: Icons.snooze,
                  label: t.snooze,
                  items: () => occurrenceAnswerItems(
                    t,
                    (answer) => answer,
                    level: widget.notes.store.snoozeLevel,
                    snooze: true,
                    notToday: false,
                    tomorrow: false,
                  ),
                  onAnswer: (answer) => _answer(open, answer),
                ),
              AnswerButton(
                key: const ValueKey('open-not-today'),
                icon: Icons.remove_circle_outline,
                label: t.notToday,
                items: () => occurrenceAnswerItems(
                  t,
                  (answer) => answer,
                  snooze: false,
                  notToday: true,
                  // Tomorrow only for one of today or later.
                  tomorrow: !(open.occurrence.day < today),
                ),
                onAnswer: (answer) => _answer(open, answer),
              ),
              if (changes && open.routine.isReminder && _routines.length == 1)
                // It moves to the trash: filled on the error colour, as
                // Delete (obf-1099).
                DestructiveButton(
                  key: const ValueKey('open-done-trash'),
                  onPressed: () => _checkOff(open, trash: true),
                  child: ActionWords(
                    Icons.delete_outline,
                    Text(t.doneAndTrash),
                  ),
                ),
            ],
          ),
        ),
    ];
  }

  /// The editor, covered while the Note's Area is closed again
  /// (obf-1275): the editor stays under the cover with its text, kept as
  /// a draft, and shows again as it was once unlocked.
  @override
  Widget build(BuildContext context) {
    final area = _placed?.area;
    final page = _page(context);
    if (area == null) return page;
    return AreaLockCover(
      areaId: area.id,
      areaName: areaName(context.t, area),
      child: page,
    );
  }

  Widget _page(BuildContext context) {
    final t = context.t;
    final placed = _placed;
    if (placed == null) return Scaffold(appBar: AppBar());
    final (:note, :area, :topic, :changes, schedules: _, amends: _, author: _) =
        placed;
    final editable = changes && note.textEditable;
    // "Make a Login…" where the Kind badge offers a Login (obf-1287).
    final makesLogin = _kinds.contains(NoteKind.login);
    final when = numericDate(Localizations.localeOf(context).toString())
        .add_Hm();
    final colour = areaColour(area?.colour, Theme.of(context).brightness);
    final place = area == null
        ? (note.spawned ? t.notFiled : t.unsorted)
        : [
            areaName(t, area),
            if (topic != null) topicName(t, topic),
          ].join(' / ');
    // Its own stop button shows here, the playing bar not (obf-1155).
    return NotePageMark(
      noteId: widget.noteId,
      child: PopScope(
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) return;
          // Leaving drops the Lines left empty (#141).
          _lines.leave();
          _saveText();
        },
        child: EditHistoryScope(
          history: _history,
          child: Scaffold(
            appBar: pageBar(
              context,
              title: t.noteTitle,
              actions: [
                // First, so they stay on the bar of the narrowest phone
                // (obf-1051).
                BarAction(
                  key: const ValueKey('editor-undo'),
                  label: t.editorUndo,
                  onPressed: _history.canUndo ? _undo : null,
                  icon: Icons.undo,
                ),
                BarAction(
                  key: const ValueKey('editor-redo'),
                  label: t.editorRedo,
                  onPressed: _history.canRedo ? _redo : null,
                  icon: Icons.redo,
                ),
                // Finds words in the Note, with or without a search (obf-1047).
                BarAction(
                  key: const ValueKey('find-in-note'),
                  label: t.findInNote,
                  onPressed: _openFind,
                  icon: Icons.search,
                ),
                // A page turned keeps its way back.
                if (_wide || _wideRead || _turn.pressed)
                  ..._turn.button(context, spotlight: 'editor-turn'),
                CalendarButton(choices: _calendarChoices),
                BarAction(
                  key: const ValueKey('note-history'),
                  label: t.historyTitle,
                  onPressed: _openHistory,
                  icon: Icons.history,
                ),
                BarAction(
                  key: const ValueKey('editor-revert'),
                  label: t.revertAllChanges,
                  onPressed: _history.canUndo
                      ? () => unawaited(_revertAll())
                      : null,
                  icon: Icons.reply_all_outlined,
                ),
                // A box on each Line this Device may change, to set their
                // reappear time at once (obf-1359); always in ⋮.
                if (_selectsLines)
                  BarAction(
                    key: const ValueKey('editor-select-lines'),
                    label: t.shoppingSelectLines,
                    onPressed: () => _selectingLines.value = {},
                    icon: Icons.highlight_alt_outlined,
                    inMenu: true,
                  ),
              ],
            ),
            body: Column(
              children: [
                if (_finding)
                  FindBar(
                    controller: _findWords,
                    focusNode: _findFocus,
                    at: _hitAt,
                    count: _hits.length,
                    onChanged: _findChanged,
                    onPrevious: () => _stepHit(-1),
                    onNext: () => _stepHit(1),
                    onClose: _closeFind,
                    onSearchAll: TagSearchScope.of(context) == null
                        ? null
                        : _searchAll,
                  ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, room) => Column(
                      children: [
                        Expanded(
                          child: FindScope(
                            marks: _findMarks,
                            child: SelectionSearchScope(
                              onSearch: _openFind,
                              child: _body(t, placed, note, editable, when),
                            ),
                          ),
                        ),
                        // The groups on the window, not in the Note: the
                        // text takes the rest and moves on its own
                        // (obf-1239); the groups open take at most a third.
                        _groupsBar([
                          ?_group(
                            'this-note',
                            t.editorGroupThisNote,
                            Icons.tune,
                            [
                              ('editor-kind', true),
                              ('editor-place', true),
                              ('editor-favourite', _star != null),
                              (
                                'editor-code-language',
                                placed.changes &&
                                    note.textFormat == TextFormats.code,
                              ),
                              ('editor-make-login', makesLogin),
                            ],
                            [
                              _badges(placed, when, place, colour),
                              // A Login of the Note's lines (obf-1287).
                              if (makesLogin)
                                Spotlight(
                                  id: 'editor-make-login',
                                  child: _groupButton(
                                    key: const ValueKey('editor-make-login'),
                                    label: t.makeLogin,
                                    onPressed: () =>
                                        unawaited(_makeLoginOfLines()),
                                    icon: Icons.account_circle_outlined,
                                  ),
                                ),
                            ],
                          ),
                          ..._groups(t, placed, note, editable),
                        ], room.maxHeight),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// "Search all Notes" in the find bar (obf-1055): the search over every
  /// Note for its words opens on top, as a tap on a tag does (ADR 0032);
  /// back comes back to this Note.
  void _searchAll() {
    final words = _findWords.text.trim();
    if (words.isEmpty) return;
    _saveText();
    TagSearchScope.of(context)?.call(context, words);
  }

  /// The page under the top bar and the find bar.
  Widget _body(
    AppLocalizations t,
    PlacedNote placed,
    Note note,
    bool editable,
    DateFormat when,
  ) {
    final changes = placed.changes;
    return ListView(
      controller: _scroll,
      // The bar of groups under it keeps clear of the system's bars.
      padding:
          const EdgeInsets.all(16) +
          MediaQuery.paddingOf(context).copyWith(bottom: 0),
      children: [
        if (!note.textEditable) ...[
          const NewerFormatNote(key: ValueKey('note-newer-format')),
          const SizedBox(height: 8),
        ],
        ..._openLines(t, changes),
        ValueListenableBuilder(
          valueListenable: _pasteEmpty,
          builder: (context, empty, _) => empty
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    t.pasteEmpty,
                    key: const ValueKey('paste-empty'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        // The Note's text and its Sections read on as one text, each
        // Section under a tear line, in no box of its own (#307).
        Embossed(
          strong: note.importance == Importance.important,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_named)
                  _nameAndDescription(note, editable: editable)
                else
                  // The Format bar shows only while typing; its tip
                  // points at the text it formats (obf-1214), as the
                  // tip of a rich paste does (obf-1174).
                  Spotlight(
                    id: 'editor-split',
                    on: _splits.contains(widget.noteId),
                    child: Spotlight(
                      id: 'editor-rich-paste',
                      on: editable && note.textFormat != TextFormats.code,
                      child: Spotlight(
                        id: 'editor-format-bar',
                        on: editable && widget.notes.store.advanced,
                        child: TwoRowTextField(
                          key: const ValueKey('note-text'),
                          // Split to own Note on marked text (obf-1236).
                          selectionItems: (value) =>
                              _splitItems(widget.noteId, value),
                          controller: _text,
                          twoRows: _twoRows,
                          readOnly: !editable,
                          autofocus: widget.typeText && editable,
                          // ☐ goes in at the cursor; a tap on a box ticks it,
                          // also where the text is only read (ADR 0035).
                          boxes: true,
                          bar: widget.notes.store.advanced,
                          onBox: _tapBox,
                          // The first format is written at once (ADR 0033).
                          formats: true,
                          onFormatted: () => setState(_saveText),
                          // Image places one of its photos in it (obf-1183).
                          onImage: _imagesToPlace,
                          // A paste from Word, Teams or a web page keeps its
                          // formats (obf-1174).
                          richPaste: true,
                          // A paste that looks like code offers it (#213).
                          onCodePasted:
                              editable &&
                                  _kind == NoteKind.plain &&
                                  note.textFormat != TextFormats.code
                              ? (pasted) => setState(() {
                                  _offersCode = true;
                                  _pastedCode = pasted;
                                })
                              : null,
                          style: Theme.of(context).textTheme.bodyLarge,
                          decoration: const InputDecoration(
                            filled: false,
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                // The kind's content right under its name, in the same
                // card (#188, obf-1071): nothing while the Note is no
                // Checklist, Shopping List or Tally.
                ChecklistSection(
                  key: const ValueKey('checklist-section'),
                  notes: widget.notes,
                  noteId: widget.noteId,
                  typed: _lines,
                  startLine: widget.typeLines,
                ),
                ShoppingSection(
                  key: const ValueKey('shopping-section'),
                  notes: widget.notes,
                  noteId: widget.noteId,
                  typed: _lines,
                  startLine: widget.typeLines,
                  selecting: _selectingLines,
                ),
                // A Tally's latest entries and charts above its setup
                // (obf-1226).
                EditorTally(
                  key: const ValueKey('tally-editor-card'),
                  notes: widget.notes,
                  noteId: widget.noteId,
                ),
                TallySetup(
                  key: const ValueKey('tally-section'),
                  notes: widget.notes,
                  noteId: widget.noteId,
                ),
                // An Account's balance, Transactions and months
                // (obf-1245).
                EditorAccount(
                  key: const ValueKey('account-editor-card'),
                  notes: widget.notes,
                  noteId: widget.noteId,
                ),
                // A Note of a kind keeps them below, as its diary part
                // (#188).
                if (!_named) ...[
                  for (final (i, section) in _sections.indexed)
                    ..._sectionPart(i, section, note, when),
                  if (_sections.isNotEmpty) const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ),
        if (_offersCode && !_named) _codeOffer(t),
        // Under the text, as the code offer: the text is one field, so
        // nothing stands between its lines (obf-1235).
        ValueListenableBuilder(
          valueListenable: _offersFormatting,
          builder: (context, offers, _) =>
              offers ? _formattingOffer(t) : const SizedBox.shrink(),
        ),
        if (_sessionDraft case final draft?) ...[
          const SizedBox(height: 16),
          SessionNoteSetup(
            draft: draft,
            changes: _setsUp,
            onChanged: _sessionChanged,
            onNewTally: _newPoolTally,
          ),
        ],
        // A Session's panels keep their own space under them.
        if (_sessionDraft == null) const SizedBox(height: 16),
        // Its past runs (#264), under its settings.
        if (_sessionDraft != null) ...[
          const SizedBox(height: 16),
          EditorPanel(
            heading: context.t.sessionRuns,
            child: SessionRuns(notes: widget.notes, noteId: widget.noteId),
          ),
        ],
        for (final hash in note.photos) ...[
          const SizedBox(height: 16),
          // A photo placed in the text shows there, not again here
          // (obf-1183); its buttons stay.
          ValueListenableBuilder(
            key: ValueKey('beside:$hash'),
            valueListenable: _placedPhotos,
            builder: (context, placed, _) => placed.contains(hash)
                ? const SizedBox.shrink()
                : NotePhoto(
                    key: ValueKey(hash),
                    hash: hash,
                    onTap: () => viewPhoto(context, hash),
                  ),
          ),
          ..._actionRow([
            ..._againButton(note.id, hash, photo: true),
            ..._removeButton(note.id, hash, photo: true),
          ]),
        ],
        for (final hash in note.recordings) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: RecordingButton(
              key: ValueKey(hash),
              hash: hash,
              noteId: note.id,
              compact: false,
            ),
          ),
          Transcribing(
            key: ValueKey('transcript:$hash'),
            hash: hash,
            compact: false,
          ),
          ..._actionRow([
            ..._againButton(note.id, hash, photo: false),
            ..._removeButton(note.id, hash, photo: false),
          ]),
        ],
        ..._fileParts(
          note.id,
          note.attachments,
          note.attachmentTexts,
          note.removedAttachmentTexts,
        ),
        // A Note of a kind's Sections, its diary part under all else
        // (#188), each under a tear line in no box, its text where
        // the text above begins (#307).
        if (_named)
          for (final (i, section) in _sections.indexed)
            Padding(
              key: ValueKey('section:${section.id}'),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _sectionPart(i, section, note, when),
              ),
            ),
        // Its parts after its Sections and files, as one document
        // (obf-1238).
        PartsPart(
          notes: widget.notes,
          parts: _parts,
          orders: _ordersParts,
          removable: _partsRemovable,
          onOrder: _orderParts,
          onRemove: (relation) {
            _saveText();
            removeRelation(context, widget.notes.store, relation);
            _reload();
          },
        ),
        // After its Sections and parts, before Linked from (obf-1237).
        RelationsPart(
          store: widget.notes.store,
          relations: _relations,
          removable: _relationsRemovable,
          onRemove: (relation) {
            _saveText();
            removeRelation(context, widget.notes.store, relation);
            _reload();
          },
          onEdit: (shown) => unawaited(_editRelation(shown)),
          addsEntry: _relationsAddEntry,
          onAddEntry: (tally) => unawaited(_addRelatedEntry(tally)),
        ),
        // At the Note's end, after its Sections (obf-1035).
        if (_linkedFrom.isEmpty)
          LinkedFrom(linking: _linkedFrom)
        else
          Spotlight(
            id: 'editor-linked-from',
            child: LinkedFrom(linking: _linkedFrom),
          ),
      ],
    );
  }
}

/// The icon of the text format badge (#213), the same for every format;
/// the badge shows the format itself as [textFormatIcon].
const textFormatBadgeIcon = Icons.text_format;

/// The value icon of the text format [format] in its badge (#213).
IconData textFormatIcon(String format) => switch (format) {
  TextFormats.markdown => Icons.text_fields,
  TextFormats.code => Icons.code,
  _ => Icons.short_text,
};

/// The text format [format] in words (#213).
String textFormatName(AppLocalizations t, String format) => switch (format) {
  TextFormats.markdown => t.textFormatFormatted,
  TextFormats.code => t.textFormatCode,
  _ => t.textFormatPlain,
};

/// The icon of the kind badge (#192), the same for every kind; the
/// badge shows the kind itself in words, [kindName] (#310).
const kindBadgeIcon = Icons.category_outlined;

/// The value icon of the Importance [importance] in its badge (#192).
IconData importanceIcon(Importance importance) => switch (importance) {
  Importance.important => Icons.priority_high,
  Importance.normal => Icons.horizontal_rule,
  Importance.unimportant => Icons.low_priority,
};

/// The value icon of a Shopping List's or a Checklist's Show on the
/// Agenda [shows] in its badge (#192, #219).
IconData listOnAgendaIcon(ListOnAgenda shows) => switch (shows) {
  ListOnAgenda.off => switchIcon(false),
  ListOnAgenda.count => Icons.onetwothree,
  ListOnAgenda.lines => Icons.format_list_bulleted,
};

/// The icon of the kind [kind] (#188), as a Pack's tree shows it.
IconData kindIcon(NoteKind kind) => switch (kind) {
  NoteKind.plain => Icons.notes,
  NoteKind.checklist => Icons.checklist,
  NoteKind.shoppingList => Icons.shopping_cart_outlined,
  NoteKind.tally => Icons.bar_chart,
  NoteKind.session => Icons.fitness_center,
  NoteKind.login => Icons.account_circle_outlined,
  NoteKind.person => Icons.person_outline,
  NoteKind.account => Icons.account_balance_wallet_outlined,
};

/// The kind [kind] in words.
String kindName(AppLocalizations t, NoteKind kind) => switch (kind) {
  NoteKind.plain => t.kindPlain,
  NoteKind.checklist => t.checklistHeading,
  NoteKind.shoppingList => t.shoppingHeading,
  NoteKind.tally => t.tallyHeading,
  NoteKind.session => t.session,
  NoteKind.login => t.kindLogin,
  NoteKind.person => t.kindPerson,
  NoteKind.account => t.kindAccount,
};

/// Says that a text is in a format this version does not know and shows
/// as it is stored: a newer version of the app is needed to change it.
class NewerFormatNote extends StatelessWidget {
  const NewerFormatNote({super.key});

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 20, color: muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            context.t.textNewerFormat,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

/// One embossed block of an editor, with an optional heading.
class EditorPanel extends StatelessWidget {
  final String? heading;
  final Widget child;

  const EditorPanel({super.key, required this.child, this.heading});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Embossed(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (heading case final heading?) ...[
              Text(heading, style: sectionHeading(context)),
              const SizedBox(height: 8),
            ],
            child,
          ],
        ),
      ),
    ),
  );
}

/// Asks once whether a photo or voice recording goes while its text
/// stays, or a text while its file stays: true to remove it, null to
/// cancel.
class _RemoveDialog extends StatelessWidget {
  final String title;
  final String detail;

  const _RemoveDialog({required this.title, required this.detail});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(title),
      content: Text(detail),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        DestructiveButton(
          key: const ValueKey('remove-media-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: ActionWords(Icons.delete_outline, Text(t.remove)),
        ),
      ],
    );
  }
}

/// Asks for the text of a new Section.
class _AmendDialog extends StatefulWidget {
  /// Whether the text is typed in two rows (UI laws, "Text editor").
  final bool twoRows;

  /// Whether the format bar shows: only in Advanced (#197).
  final bool bar;

  const _AmendDialog({required this.twoRows, required this.bar});

  @override
  State<_AmendDialog> createState() => _AmendDialogState();
}

class _AmendDialogState extends State<_AmendDialog> {
  /// Formatted once a format is applied (ADR 0033).
  late final _text = TagTextController(hideMarks: widget.twoRows);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    // The dialog stays clear of what rides on the keyboard.
    final below = keyboard > 0
        ? keyboard +
              TwoRowTextField.above(
                context,
                twoRows: widget.twoRows,
                bar: widget.bar,
              )
        : keyboard;
    return MediaQuery(
      data: media.copyWith(
        viewInsets: media.viewInsets.copyWith(bottom: below),
      ),
      child: AlertDialog(
        title: Text(t.addAPart),
        content: TwoRowTextField(
          controller: _text,
          twoRows: widget.twoRows,
          autofocus: true,
          formats: true,
          bar: widget.bar,
          decoration: InputDecoration(hintText: t.amendHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: ActionWords(Icons.close, Text(t.cancel)),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(context)
                    .pop((text: _text.text, markdown: _text.markdown)),
            child: ActionWords(Icons.add, Text(t.add)),
          ),
        ],
      ),
    );
  }
}
