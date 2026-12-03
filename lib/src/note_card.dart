import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'app_links.dart' show LinkedFrom;
import 'app_lock.dart';
import 'area_look.dart';
import 'attachment_views.dart';
import 'calendar_platform.dart';
import 'card_occurrences.dart';
import 'checklist_view.dart';
import 'favourites_view.dart';
import 'found_marks.dart';
import 'frogs_screen.dart' show FrogIcon;
import 'hidden_from_ai_view.dart';
import 'iphone_words.dart';
import 'l10n.dart';
import 'look.dart';
import 'menu_groups.dart';
import 'ocr_platform.dart';
import 'person_screen.dart';
import 'photo_views.dart';
import 'place_names.dart';
import 'profile.dart';
import 'shopping_list_view.dart';
import 'speech_platform.dart';
import 'table_screen.dart';
import 'session_note.dart';
import 'tally_view.dart';
import 'tap_mark.dart';
import 'text_images.dart';
import 'text_marks_view.dart';
import 'voice_platform.dart';

/// What a Note's card spawns from it: "Routine, Reminder, Frog or
/// Session", a Routine or Reminder by one "Remind me…" (#344), whose
/// editor starts as a Reminder.
enum Spawn { remind, frog, session }

/// A Note with the Area and Topic it is filed in, read once per change.
/// A Note with where it is filed, what this Device may do to it in a
/// Shared Area (ADR 0013): change it ([changes]: file, merge, edit,
/// delete), give it Routines or Reminders ([schedules]) and add to it
/// ([amends]), and the Profile of the other person who wrote it
/// ([author], ADR 0017; null for the user's own).
typedef PlacedNote = ({
  Note note,
  Area? area,
  Topic? topic,
  bool changes,
  bool schedules,
  bool amends,
  Profile? author,
});

/// Looks up where [note] is filed, what this Device may do to it, and
/// whose it is.
PlacedNote placeNote(Places places, Note note) {
  final store = places.store;
  return _placed(
    places,
    note,
    changes: store.mayChange(note.id),
    schedules: store.mayManage(store.areaOf(note.id)),
    amends: store.mayWriteIn(note.id),
    author: store.authorOf(note.id),
  );
}

/// [placeNote] for each of [notes], in their order, for a list: what
/// this Device may do to them and whose they are read for all of them
/// at once, and each Area and Topic once (obf-1069).
List<PlacedNote> placeNotes(Places places, Iterable<Note> notes) {
  final list = notes.toList();
  final access = places.store.accessOf([for (final note in list) note.id]);
  final topics = <String, Topic?>{};
  final areas = <String, Area?>{};
  return [
    for (final note in list)
      if (access[note.id] case final a?)
        _placed(
          places,
          note,
          changes: a.changes,
          schedules: a.schedules,
          amends: a.amends,
          author: a.author,
          topics: topics,
          areas: areas,
        ),
  ];
}

/// [placeNotes] of [notes] without those [lock] hides, filed into a
/// locked Area closed now: each Area's lock is read once for the list,
/// from where the Notes are placed, not once per Note (obf-1068).
List<PlacedNote> placeNotesShown(
  Places places,
  Iterable<Note> notes,
  AppLock? lock,
) {
  final placed = placeNotes(places, notes);
  if (lock == null) return placed;
  final closed = <String, bool>{};
  bool hides(PlacedNote p) {
    // The Area as the lock finds it: a Topic's, or the place itself.
    final area = p.topic?.areaId ?? p.area?.id;
    return area != null && (closed[area] ??= lock.isAreaClosed(area));
  }

  return [
    for (final p in placed)
      if (!hides(p)) p,
  ];
}

/// [note] with what this Device may do to it and whose it is, and where
/// it is filed, its Topic and Area looked up in [topics] and [areas]
/// first when given.
PlacedNote _placed(
  Places places,
  Note note, {
  required bool changes,
  required bool schedules,
  required bool amends,
  required Profile? author,
  Map<String, Topic?>? topics,
  Map<String, Area?>? areas,
}) {
  final place = note.place;
  if (place == null) {
    return (
      note: note,
      area: null,
      topic: null,
      changes: changes,
      schedules: schedules,
      amends: amends,
      author: author,
    );
  }
  Topic? topicById(String id) => switch (topics) {
    null => places.topicById(id),
    final held when held.containsKey(id) => held[id],
    final held => held[id] = places.topicById(id),
  };
  Area? areaById(String id) => switch (areas) {
    null => places.areaById(id),
    final held when held.containsKey(id) => held[id],
    final held => held[id] = places.areaById(id),
  };
  final topic = topicById(place);
  final area = areaById(topic?.areaId ?? place);
  return (
    note: note,
    area: area,
    topic: topic,
    changes: changes,
    schedules: schedules,
    amends: amends,
    author: author,
  );
}

/// [location] as shown: degrees to four places, about ten metres.
String coordinatesText(Coordinates location) =>
    '${location.latitude.toStringAsFixed(4)}, '
    '${location.longitude.toStringAsFixed(4)}';

/// Where [capture] happened as shown on a card and in its Capture Context:
/// its Named Place, else its coordinates; null while unknown.
String? whereCaptured(CaptureContext capture) =>
    capture.namedPlace?.name ??
    switch (capture.location) {
      final location? => coordinatesText(location),
      null => null,
    };

/// What a card's calendar entries offer: adding the Note, or an event
/// of its Routines and Reminders, to the calendar, and all of those
/// events as one calendar file when there are any.
typedef NoteCalendar = ({List<CalendarChoice> add, CalendarChoice? file});

/// What a card's ⋮ menu offers to remove: a photo or file while its
/// text stays, a recording while its Transcript stays (obf-1207).
enum RemovedMedia { photo, recording, file }

/// A photo, voice recording or Attachment (#267) [hash] of [kind] a
/// card's ⋮ menu offers to remove, with its [text], empty for a
/// recording without a Transcript, shown to tell several apart; [run]
/// asks once and removes it (ADR 0020).
typedef MediaRemoval = ({
  RemovedMedia kind,
  String hash,
  String text,
  VoidCallback run,
});

/// What a card's ⋮ menu offers beyond filing, scheduling and merging:
/// opening the Note editor, and the actions it has. An entry is left out
/// when its callback is null.
class NoteActions {
  /// Opens the Note's editor, as a long press on the card does.
  final VoidCallback? onEdit;

  /// Sets the Importance of a Note being captured, picked in the menu;
  /// a card leaves it out, its editor's badge changes it (#182).
  final ValueChanged<Importance>? onImportance;

  /// Sends the Note to a person as a Sent Item.
  final VoidCallback? onSend;

  /// Hands the Note's text, photos and recordings to another app.
  final VoidCallback? onShare;

  /// Puts the text of the Note and of its Sections on the clipboard
  /// (#183).
  final VoidCallback? onCopy;

  /// Opens the tree of a Pack exported from the Note (#164).
  final VoidCallback? onExportPack;

  /// Writes the Note as an AXT file and shares it (obf-1145).
  final VoidCallback? onExportAxt;

  /// Removes the Note's "From …" badge (#164), naming [packFrom].
  final VoidCallback? onRemovePackFrom;
  final String? packFrom;

  /// The calendar choices, read as the menu opens; only shown with a
  /// calendar.
  final NoteCalendar Function()? calendar;

  /// Adds a Section to the Note.
  final VoidCallback? onAmend;

  /// The photos and recordings that may go while their texts stay, read
  /// as the menu opens.
  final List<MediaRemoval> Function()? removals;

  /// Whether the Note is a Tally, read as the menu opens: the menu then
  /// offers [onAddEntry], else [onMakeTally].
  final bool Function()? isTally;

  /// Opens the field page that makes the Note a Tally (#103).
  final VoidCallback? onMakeTally;

  /// Opens the entry page of the Note's Tally.
  final VoidCallback? onAddEntry;

  /// Puts a shortcut to the entry page of the Note's Tally on the home
  /// screen, on the iPhone into the app icon's menu (#284); offered, as
  /// [onAddEntry], only for a Tally.
  final VoidCallback? onAddToHome;

  /// What the menu offers of a Checklist (#120), read as the menu opens:
  /// whether the Note is one, and making it one, turning it back into a
  /// plain Note, unchecking all of its Lines and its "Show on the Agenda"
  /// (#143), each left out when null.
  final ChecklistMenu Function()? checklist;

  /// Picks a Shopping List for the lines of a Note being captured
  /// (#124), read as the menu opens, with its entry's words: "Add to
  /// Weekly" where there is one list to add to (#276); left out while it
  /// is null or gives null.
  final ({String label, VoidCallback run})? Function()? addToShopping;

  /// Whether the Note shows after each box who ticked it last and when,
  /// and switching that, read as the menu opens (ADR 0035); left out
  /// while it is null or gives null, as for a Note without boxes.
  final ({bool on, VoidCallback toggle})? Function()? showTicks;

  /// Whether the Note is marked Hidden from AI and switching the mark,
  /// read as the menu opens (#267, [hiddenFromAiEntry]); left out while
  /// it is null or gives null, as in a Shared Area.
  final ({bool on, VoidCallback toggle})? Function()? hideFromAi;

  /// Whether the Note is a Favourite and switching its star, read as the
  /// menu opens (obf-1208, [starEntry]); left out while it is null or
  /// gives null, as for a Note in the trash.
  final ({bool on, VoidCallback toggle})? Function()? star;

  /// Deletes the Note, after asking once.
  final VoidCallback? onDelete;

  /// Whether Frogs and Sessions are offered to spawn: only in Advanced
  /// (#197).
  final bool advanced;

  const NoteActions({
    this.onEdit,
    this.onImportance,
    this.onSend,
    this.onShare,
    this.onExportPack,
    this.onExportAxt,
    this.onRemovePackFrom,
    this.packFrom,
    this.onCopy,
    this.calendar,
    this.onAmend,
    this.removals,
    this.isTally,
    this.onMakeTally,
    this.onAddEntry,
    this.onAddToHome,
    this.checklist,
    this.addToShopping,
    this.showTicks,
    this.hideFromAi,
    this.star,
    this.onDelete,
    this.advanced = true,
  });
}

/// The Checklist and Shopping List entries of a card's ⋮ as the menu
/// opens (#120, #122): [isList] while the Note is either; [onAgenda] how
/// a Shopping List (#186) or a Checklist without a Routine (#219) shows
/// on this person's Agenda, and choosing that.
typedef ChecklistMenu = ({
  bool isList,
  VoidCallback? make,
  VoidCallback? makeShopping,
  VoidCallback? toPlain,
  VoidCallback? uncheckAll,
  ListOnAgendaChoice? onAgenda,
});

/// How a Shopping List or a Checklist shows on this person's Agenda
/// (#186, #219), and choosing another way.
typedef ListOnAgendaChoice = ({
  ListOnAgenda shows,
  ValueChanged<ListOnAgenda> choose,
});

/// The three ways a Shopping List or a Checklist shows on the Agenda with
/// their words, in the order they are offered.
List<(ListOnAgenda, String)> listOnAgendaOptions(AppLocalizations t) => [
  (ListOnAgenda.off, t.settingOff),
  (ListOnAgenda.count, t.shoppingOnAgendaCount),
  (ListOnAgenda.lines, t.shoppingOnAgendaLines),
];

/// A Note drawn as a softly embossed card, top to bottom: the Profile of
/// the other person who wrote it, picture and name (none on the user's
/// own, ADR 0017); "From …" when a Pack brought it unclaimed (#164);
/// with [showPlace] where it is filed; then, with no divider, the Note in
/// its compact or its detailed view ([full], #189), its text in the
/// second row (#330).
/// Its Area's colour runs down the left edge and its icon leads the place
/// line. An important Note gets an accent marker and a stronger emboss, an
/// unimportant one is dimmed (UI laws, "Cards").
///
/// The compact view is a glance by the Note's kind ([_CompactNote]), with
/// ⋮ top right and no buttons at the bottom and no Capture Context. The
/// detailed view shows the whole Note (#114): its text, every photo at
/// full width with its Photo Text under it and every recording with its
/// Transcript, both labelled and dimmed, its Capture Context as one line
/// under its text (#170), then each of its [sections], oldest first, the
/// same way, then the Notes that link to it ([linkedFrom], obf-1035); and
/// under a separator its action row, icons only: file it,
/// spawn a Routine, Reminder, Frog or Session from it, merge it, a pencil
/// opening the editor (#281) and ⋮ for the rest with words.
class NoteCard extends StatelessWidget {
  final Note note;

  /// Formats the capture time; the list makes it once for all cards.
  final DateFormat when;

  /// The Area the Note sits in, directly or through [topic]; null while
  /// it is Unsorted.
  final Area? area;
  final Topic? topic;

  /// The Profile of the other person who wrote the Note; null for the
  /// user's own, which shows no Profile line.
  final Profile? author;

  /// Whether the card says its Area and Topic, or Unsorted: not in the
  /// list of the Area or Topic it is in (#330).
  final bool showPlace;

  /// Opens "file into…"; no button when null.
  final VoidCallback? onFile;

  /// Opens "merge into…", on an Unsorted Note's card named "Add to
  /// Note…" (#308); no button when null.
  final VoidCallback? onMerge;

  /// Spawns a Routine, Reminder, Frog or Session from the Note, picked
  /// from a menu that opens at the button; no button when null.
  final ValueChanged<Spawn>? onSchedule;

  /// The ⋮ menu's actions; no ⋮ when null.
  final NoteActions? actions;

  /// Whether the card shows its detailed view, the whole Note with its
  /// Sections, rather than its compact view (#189).
  final bool full;

  /// Reads the Note's Sections, oldest first, for [full]; once per Note
  /// read, never while building.
  final List<Section> Function()? sections;

  /// The Notes that link to it (obf-1035), shown at the end of a [full]
  /// card after its Sections under "Linked from"; nothing when empty, and
  /// never on a compact one.
  final List<Note> linkedFrom;

  /// What a tap on the card does: switch its view in a list (#189), pick
  /// it in "merge into…"; nothing when null.
  final VoidCallback? onTap;

  /// Opens the Note's editor on a long press; nothing when null.
  final VoidCallback? onEdit;

  /// Shown where the action row goes, e.g. the trash's restore.
  final Widget? footer;

  /// The Note's Checklist, if it is one: its Lines on a [full] card, how
  /// many are open on a compact one (#120, #189); nothing when null.
  final NoteChecklist? checklist;

  /// The Note's Shopping List, if it is one: its open Lines on a [full]
  /// card, the struck ones folded under them, how many are open on a
  /// compact one (#122, #189); nothing when null.
  final NoteShoppingList? shopping;

  /// The Notes the Note's Tally is read from, if it is one: on a [full]
  /// card its chart, its entries and "Add entry" under its name (#190);
  /// nothing when null.
  final Notes? tally;

  /// The Notes the Note's Session is read from, if it is one: on a [full]
  /// card its pool, today's picks of its Routines and its last weeks
  /// (#191); nothing when null.
  final Notes? session;

  /// Reads the Note's kind (#188), never while building: a Note of a
  /// kind shows its name as the title, on a [full] card its description
  /// folded under it; a plain Note when null.
  final NoteKind Function()? kind;

  /// Reads what the compact view says under the name of the Note's Tally
  /// or of its Session (#189, #191), never while building; nothing when
  /// null.
  final List<String> Function()? glance;

  /// How the boxes of the Note's text, or of a Section's, given by its
  /// entity and its boxes, are ticked (ADR 0035): each ☐, ✅ or ❌ opens
  /// Check, Fail, Open and its History at the finger; they are plain
  /// characters when null.
  final BoxTicking Function(String entity, List<ShownBox> boxes)? boxes;

  /// Changes a table of the Note's text in its full-screen view (ADR
  /// 0033); the table is only read there when null, as a Section's.
  final TableEditing? onTable;

  /// Today's Occurrences of the Note's Routines and Reminders, a box for
  /// each in either view that ticks it as on the Agenda (#215); none when
  /// null.
  final NoteOccurrences? occurrences;

  /// Puts the Note into a list's selection or takes it out (#273): a
  /// box at the card's top left, ticked while [selected]; the only thing
  /// that does, as a tap still switches the view. No box when null.
  final ValueChanged<bool>? onSelect;
  final bool selected;

  /// Whether the Note is Hidden from AI, by its own mark or another's,
  /// such as its Area's (#267): a shield beside the Important marker
  /// says so.
  final bool hiddenFromAi;

  /// Whether the Note is a Favourite (obf-1208): a small star beside the
  /// Important marker says so.
  final bool starred;

  /// The places a search found in the Note (obf-1047), listed over its
  /// text in the detailed view and under it in the compact one: the
  /// first [shownFindings], each its line with the place on a tint, whose
  /// tap runs [onFinding] with it, then how many more, whose tap runs it
  /// with the first of them. None when empty.
  final List<Finding> findings;
  final ValueChanged<Finding>? onFinding;

  /// How many places a search found a card lists.
  static const shownFindings = 3;

  /// How much faded an unimportant card is drawn.
  static const unimportantOpacity = 0.55;

  /// How many photo thumbnails a card shows; the rest are counted.
  static const shownPhotos = 3;

  /// How tall a photo in the detailed view may get, so one of extreme
  /// proportions cannot stretch the card.
  static const photoHeight = 480.0;

  const NoteCard({
    super.key,
    required this.note,
    required this.when,
    this.area,
    this.topic,
    this.author,
    this.showPlace = false,
    this.onFile,
    this.onMerge,
    this.onSchedule,
    this.actions,
    this.full = false,
    this.sections,
    this.linkedFrom = const [],
    this.onTap,
    this.onEdit,
    this.footer,
    this.checklist,
    this.shopping,
    this.tally,
    this.session,
    this.kind,
    this.glance,
    this.boxes,
    this.onTable,
    this.occurrences,
    this.onSelect,
    this.selected = false,
    this.hiddenFromAi = false,
    this.starred = false,
    this.findings = const [],
    this.onFinding,
  });

  /// Where the first line with words of [text] starts and ends, without
  /// the spaces around it, as a compact card shows it; in a [formatted]
  /// text opening with a code block, the first after its fence.
  static (int, int) firstLine(String text, {bool formatted = false}) {
    final start = text.length - text.trimLeft().length;
    var end = start;
    while (end < text.length && text[end] != '\n' && text[end] != '\r') {
      end++;
    }
    final first = (
      start,
      start + text.substring(start, end).trimRight().length,
    );
    if (!formatted) return first;
    // A code block's opening fence shows nothing: its first line stands
    // in (#212).
    final block = Markdown.parse(text)[Markdown.lineAt(text, start)];
    if (block.code case final code? when code.firstLine == block.line) {
      return nextLines(text, block.end, 1) ?? first;
    }
    return first;
  }

  /// Where the [count] lines after [from] in [text] start and end, from
  /// the first with words, without the spaces around them, as a compact
  /// card shows them under a plain Note's first line (#189); null when no
  /// words follow.
  static (int, int)? nextLines(String text, int from, [int count = 2]) {
    final rest = text.substring(from);
    final start = from + rest.length - rest.trimLeft().length;
    if (start >= text.length) return null;
    var end = start;
    for (var lines = 0; end < text.length; end++) {
      if (text[end] == '\n' && ++lines == count) break;
    }
    return (start, start + text.substring(start, end).trimRight().length);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final area = this.area;
    final topic = this.topic;
    final colour = areaColour(area?.colour, Theme.of(context).brightness);
    // A Note that spawned a Routine is not Unsorted, though not filed.
    final place = !showPlace
        ? null
        : area == null
        ? (note.spawned ? null : t.unsorted)
        : [
            areaName(t, area),
            if (topic != null) topicName(t, topic),
          ].join(' / ');
    final important = note.importance == Importance.important;
    final footer = this.footer;
    final actions = this.actions;
    final checklist = this.checklist;
    final shopping = this.shopping;
    final tally = full ? this.tally : null;
    final session = full ? this.session : null;
    // A Note is at most one of them; the others draw nothing. A Tally's
    // and a Session's compact view is its glance.
    Widget? lists(bool full) =>
        checklist == null &&
            shopping == null &&
            tally == null &&
            session == null
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (checklist != null)
                CardChecklist(
                  noteId: note.id,
                  checklist: checklist,
                  full: full,
                ),
              if (shopping != null)
                CardShoppingList(
                  noteId: note.id,
                  shopping: shopping,
                  full: full,
                ),
              if (tally != null) CardTally(notes: tally, noteId: note.id),
              if (session != null)
                CardSession(notes: session, noteId: note.id, kind: kind),
            ],
          );
    final acts =
        onFile != null ||
        onSchedule != null ||
        onMerge != null ||
        actions != null;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (author case final author?) ...[
          _AuthorLine(noteId: note.id, author: author),
          const SizedBox(height: 4),
        ],
        // Who a Pack it came from is from, until removed (#164).
        if (actions?.packFrom case final from?)
          Row(
            key: ValueKey('pack-from-${note.id}'),
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Flexible(child: Text(t.packFrom(from), style: text.labelMedium)),
            ],
          ),
        if (place != null) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              if (areaIconData(area?.icon) case final icon?) ...[
                Icon(icon, size: 16, color: colour ?? scheme.onSurfaceVariant),
                const SizedBox(width: 4),
              ],
              Flexible(child: Text(place, style: text.labelMedium)),
            ],
          ),
        ],
      ],
    );
    // Its time and place show under the text of the detailed view (#170):
    // with no Profile or place over the text it has no header.
    final headed = author != null || place != null || actions?.packFrom != null;
    final importantMark = important
        ? Icon(
            Icons.label_important,
            color: scheme.primary,
            semanticLabel: t.importanceImportant,
          )
        : null;
    final hiddenMark = hiddenFromAi
        ? const HiddenFromAiMark(key: ValueKey('note-hidden-from-ai-mark'))
        : null;
    final starMark = starred
        ? const FavouriteMark(key: ValueKey('note-favourite-mark'))
        : null;
    final marks = <Widget>[?importantMark, ?hiddenMark, ?starMark];
    final marker = marks.length > 1
        ? Column(mainAxisSize: MainAxisSize.min, children: marks)
        : marks.firstOrNull;
    // Only a plain Note becomes a Session (ADR 0039), and no Code text
    // (#213); a Routine of a Session Note runs it already.
    final spawnsNow = switch (kind) {
      final kind? => () => [
        for (final spawn in Spawn.values)
          if (spawn != Spawn.session ||
              (kind() == NoteKind.plain && note.textFormat != TextFormats.code))
            spawn,
      ],
      null => null,
    };
    // The compact view has no buttons at the bottom; its ⋮ sits top right
    // (#189).
    final menu = !full && actions != null
        ? _MoreButton(
            importance: note.importance,
            actions: actions,
            // What the action row offers, as the compact view has none.
            onFile: onFile,
            onSchedule: onSchedule,
            spawnsNow: spawnsNow,
            onMerge: onMerge,
          )
        : null;
    final bottom = full && acts;
    Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (headed) ...[
          if (full)
            // The Important marker beside it.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: header),
                ?marker,
              ],
            )
          else
            header,
          // No divider: the text follows in the second row (#330).
          const SizedBox(height: 4),
        ],
        // Under where it is filed, over its text (#215).
        if (occurrences case final occurrences?)
          CardOccurrences(noteId: note.id, occurrences: occurrences),
        // The places found lead the detailed view, over a long text or
        // a table unfolded to them (obf-1047); a compact one has them
        // under its lines.
        if (full && findings.isNotEmpty) ...[
          _Findings(findings: findings, onTap: onFinding),
          const SizedBox(height: 8),
        ],
        if (full)
          // With nothing over its text it starts with it, the Important
          // marker beside it.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _FullNote(
                  note: note,
                  when: when,
                  sections: sections,
                  linkedFrom: linkedFrom,
                  list: lists(true),
                  kind: kind,
                  glance: glance,
                  boxes: boxes,
                  onTable: onTable,
                ),
              ),
              if (!headed) ?marker,
            ],
          )
        else
          _CompactNote(
            note: note,
            list: lists(false),
            kind: kind,
            glance: glance,
            ticking: boxes?.call(note.id, note.boxes),
          ),
        if (!full && findings.isNotEmpty)
          _Findings(findings: findings, onTap: onFinding),
      ],
    );
    if (!full && (menu != null || marker != null)) {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              // In line with ⋮, which sits closer to the card's corner.
              padding: EdgeInsets.only(top: menu == null ? 0 : 12),
              child: content,
            ),
          ),
          Column(children: [?menu, ?marker]),
        ],
      );
    }
    if (onSelect case final select?) {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            // Beside the text's first line, clear of the coloured edge.
            padding: EdgeInsets.only(top: menu == null ? 0 : 8, right: 4),
            child: Checkbox(
              key: ValueKey('select-${note.id}'),
              value: selected,
              semanticLabel: t.selectNote,
              onChanged: markedChange(context, (on) => select(on ?? false)),
            ),
          ),
          Expanded(child: content),
        ],
      );
    }
    final card = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Embossed(
        strong: important,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          // The card's ink shows on the card, not under it.
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              onLongPress: onEdit,
              child: Container(
                decoration: colour == null
                    ? null
                    : BoxDecoration(
                        border: Border(
                          left: BorderSide(color: colour, width: 6),
                        ),
                      ),
                padding: EdgeInsets.fromLTRB(
                  16,
                  menu == null ? 16 : 4,
                  menu == null ? 16 : 4,
                  bottom ? 4 : 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    content,
                    if (bottom || footer != null) const Divider(height: 24),
                    if (bottom)
                      NoteActionRow(
                        importance: note.importance,
                        onFile: onFile,
                        onSchedule: onSchedule,
                        onMerge: onMerge,
                        actions: actions,
                        spawnsNow: spawnsNow,
                      ),
                    ?footer,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return note.importance == Importance.unimportant
        ? Opacity(opacity: unimportantOpacity, child: card)
        : card;
  }
}

/// The places a search found in a Note, on its card (obf-1047):
/// the first [NoteCard.shownFindings], each with the icon of the part it
/// lies in and its line, the place on a tint, then "+n more".
class _Findings extends StatelessWidget {
  final List<Finding> findings;
  final ValueChanged<Finding>? onTap;

  const _Findings({required this.findings, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodyMedium;
    final shown = findings.take(NoteCard.shownFindings).toList();
    final more = findings.length - shown.length;
    Widget row(Key key, Widget icon, Widget words, Finding at) {
      final tap = onTap;
      return InkWell(
        key: key,
        onTap: tap == null ? null : () => tap(at),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                icon,
                const SizedBox(width: 8),
                Expanded(child: words),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      key: const ValueKey('card-findings'),
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, finding) in shown.indexed)
            row(
              ValueKey('finding-$i'),
              Icon(_findingIcon(finding.part), size: 18, color: weak),
              ContentText(
                child: Text.rich(
                  TextSpan(
                    children: foundSpans(
                      context,
                      finding.context,
                      0,
                      finding.context.length,
                      FoundMarks([(finding.contextStart, finding.contextEnd)]),
                    ),
                  ),
                  style: style,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              finding,
            ),
          if (more > 0)
            row(
              const ValueKey('findings-more'),
              const SizedBox(width: 18),
              Text(
                t.findingsMore(more),
                style: style?.copyWith(color: theme.colorScheme.primary),
              ),
              findings[shown.length],
            ),
        ],
      ),
    );
  }
}

/// The icon of the part of a Note a place found lies in.
IconData _findingIcon(FindingPart part) => switch (part) {
  FindingPart.text => Icons.short_text,
  FindingPart.transcript => Icons.mic_none,
  FindingPart.photoText => Icons.image_outlined,
  FindingPart.fileName || FindingPart.attachmentText => Icons.attach_file,
};

/// A Note's action row, icons only, so it stays one line in every
/// language; the words show on a long press: file it, spawn one of
/// [spawns] from it (a Routine, Reminder, Frog or Session), merge it, and
/// at the end a pencil opening the editor and ⋮ for the rest with words. Each is left out when its callback is
/// null. Where the card is too narrow for all of them, as with Fat
/// fingers on a small phone (#224), the pencil and ⋮ go onto a line of
/// their own under the others, each line at the right, so no button is
/// cut. The card draws it, and so does a capture screen (#113).
class NoteActionRow extends StatelessWidget {
  /// The Importance ⋮ marks.
  final Importance importance;
  final VoidCallback? onFile;
  final ValueChanged<Spawn>? onSchedule;
  final VoidCallback? onMerge;
  final NoteActions? actions;

  /// What the spawn menu offers, in this order.
  final List<Spawn> spawns;

  /// Reads what the spawn menu offers as it opens, in place of [spawns].
  final List<Spawn> Function()? spawnsNow;

  const NoteActionRow({
    super.key = const ValueKey('note-actions'),
    required this.importance,
    this.onFile,
    this.onSchedule,
    this.onMerge,
    this.actions,
    this.spawns = Spawn.values,
    this.spawnsNow,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final actions = this.actions;
    return OverflowBar(
      alignment: MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onFile != null)
              IconButton(
                tooltip: t.fileInto,
                onPressed: onFile,
                icon: const Icon(Icons.drive_file_move_outline),
              ),
            if (onSchedule case final onSchedule? when spawns.isNotEmpty)
              PopupMenuButton<Spawn>(
                tooltip: t.routineOrReminder,
                icon: const Icon(Icons.alarm_add_outlined),
                onSelected: onSchedule,
                itemBuilder: (_) => [
                  for (final spawn in offeredSpawns(
                    spawnsNow?.call() ?? spawns,
                    advanced: actions?.advanced ?? true,
                  ))
                    PopupMenuItem(
                      value: spawn,
                      child: Text(switch (spawn) {
                        Spawn.remind => t.remindMe,
                        Spawn.frog => t.frog,
                        Spawn.session => t.spawnSession,
                      }),
                    ),
                ],
              ),
            if (onMerge != null)
              IconButton(
                tooltip: t.mergeInto,
                onPressed: onMerge,
                icon: const Icon(Icons.call_merge),
              ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The editor in one tap, beside the long press and ⋮ ▸ Edit
            // (#281).
            if (actions?.onEdit case final edit?)
              IconButton(
                key: const ValueKey('note-pencil'),
                tooltip: t.edit,
                onPressed: edit,
                icon: const Icon(Icons.edit_outlined),
              ),
            if (actions != null)
              _MoreButton(importance: importance, actions: actions),
          ],
        ),
      ],
    );
  }
}

/// What of [spawns] a Note's menus offer, in their order: Frogs and
/// Sessions only in Advanced (#197).
List<Spawn> offeredSpawns(List<Spawn> spawns, {required bool advanced}) => [
  for (final spawn in spawns)
    if (advanced || spawn == Spawn.remind) spawn,
];

/// The ⋮ of a card's action row, or of a compact card's top right: a menu
/// at the button with words (obf-1014). It leads with Edit, then the four
/// groups of the Note editor, each opening its entries in a second menu
/// at the button, and a group with nothing in it is left out:
/// **This Note**, on a compact card File into…, then, for a Note being
/// captured, its Importance, then Show ticks while it has boxes, Hidden
/// from AI, removing its "From …" badge (#164), "Add to home screen"
/// (#284) of a Tally or "Make it a Tally", "Make it a Checklist" and "Make
/// it a Shopping List" or, for one, "Show on the Agenda" (a Checklist's a
/// switch, a Shopping List's three choices as radio buttons) and "Back to
/// a plain Note"; **Add**, on a compact card Remind me… and in Advanced
/// Frog and Session… (#189, #281), then Add a part and a Tally's "Add
/// entry"; **Share**, sending, sharing, copying its text, exporting it as
/// a Pack and the calendar's; **Tidy**, on a compact card Merge into…,
/// then adding to a Shopping List, "Uncheck all" (a Checklist's), Move to
/// trash, and removing a photo, recording or file while its text stays,
/// one entry each with the start of that text under it. A group past
/// seven entries ends in "More…" (#321).
class _MoreButton extends StatelessWidget {
  final Importance importance;
  final NoteActions actions;

  /// "File into…", the Remind me…, Frog and Session… of [spawnsNow] and
  /// "Merge into…", for a compact card, which has no action row (#189,
  /// #281); left out when null.
  final VoidCallback? onFile;
  final ValueChanged<Spawn>? onSchedule;
  final List<Spawn> Function()? spawnsNow;
  final VoidCallback? onMerge;

  const _MoreButton({
    required this.importance,
    required this.actions,
    this.onFile,
    this.onSchedule,
    this.spawnsNow,
    this.onMerge,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return PopupMenuButton<VoidCallback>(
      key: const ValueKey('note-menu'),
      tooltip: t.more,
      icon: const Icon(Icons.more_vert),
      onSelected: (run) => run(),
      itemBuilder: (button) {
        final calendar = CalendarScope.of(button).available
            ? actions.calendar?.call()
            : null;
        final tally = actions.isTally?.call();
        final list = actions.checklist?.call();
        final addToShopping = actions.addToShopping?.call();
        final ticks = actions.showTicks?.call();
        final hidden = actions.hideFromAi?.call();
        final star = actions.star?.call();
        final schedule = onSchedule;
        final spawns = schedule == null
            ? const <Spawn>[]
            : offeredSpawns(
                spawnsNow?.call() ?? Spawn.values,
                advanced: actions.advanced,
              );
        PopupMenuItem<VoidCallback> drawn(
          String key,
          Widget icon,
          String label,
          VoidCallback run,
        ) => PopupMenuItem(
          key: ValueKey(key),
          value: run,
          child: Row(
            children: [
              icon,
              const SizedBox(width: 12),
              Flexible(child: Text(label)),
            ],
          ),
        );
        PopupMenuItem<VoidCallback> item(
          String key,
          IconData icon,
          String label,
          VoidCallback run,
        ) => drawn(key, Icon(icon), label, run);
        // A choice of one value as radio buttons under its heading, in a
        // menu of its own.
        PopupMenuItem<VoidCallback> choice<T>(
          String key,
          IconData icon,
          String heading,
          List<(T, String)> options,
          T current,
          ValueChanged<T> choose,
          String Function(T value) keyOf,
        ) => groupMenuItem(
          key: ValueKey(key),
          icon: Icon(icon),
          label: heading,
          value: () => unawaited(
            openMenuGroup(button, [
              // The heading the choices continue: "Importance" "Important".
              PopupMenuItem(enabled: false, child: Text(heading)),
              for (final (value, label) in options)
                PopupMenuItem(
                  key: ValueKey(keyOf(value)),
                  // A tap on the one it has changes nothing.
                  value: () {
                    if (value != current) choose(value);
                  },
                  child: Semantics(
                    checked: value == current,
                    inMutuallyExclusiveGroup: true,
                    child: Row(
                      children: [
                        Icon(
                          value == current
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                        ),
                        const SizedBox(width: 12),
                        Flexible(child: Text(label)),
                      ],
                    ),
                  ),
                ),
            ]),
          ),
        );
        final thisNote = <PopupMenuEntry<VoidCallback>>[
          if (onFile case final file?)
            item('note-file', Icons.drive_file_move_outline, t.fileInto, file),
          // Second at most, so it never goes under More… (obf-1208).
          if (star case (:final on, :final toggle))
            item(
              'note-star',
              on ? Icons.star : Icons.star_border,
              starLabel(button, on),
              toggle,
            ),
          if (actions.onImportance case final set?)
            choice(
              'note-importance',
              Icons.label_important_outline,
              t.importance,
              [
                (Importance.important, t.importanceImportant),
                (Importance.normal, t.importanceNormal),
                (Importance.unimportant, t.importanceUnimportant),
              ],
              importance,
              set,
              (value) => 'importance-${value.name}',
            ),
          if (ticks != null) showTicksItem(button, ticks),
          if (hidden != null)
            hiddenFromAiMenuItem(
              button,
              key: const ValueKey('note-hidden-from-ai'),
              value: hidden.toggle,
              on: hidden.on,
            ),
          if ((actions.onRemovePackFrom, actions.packFrom) case (
            final remove?,
            final name?,
          ))
            item(
              'note-remove-pack-from',
              Icons.inventory_2_outlined,
              t.removePackFrom(name),
              remove,
            ),
          if (tally == true)
            if (actions.onAddToHome case final home?)
              item(
                'note-add-to-home',
                Icons.add_to_home_screen,
                t.addToHomeScreenHere,
                home,
              ),
          // A Checklist or Shopping List is no Tally, and a Tally neither.
          if (tally == false && !(list?.isList ?? false))
            if (actions.onMakeTally case final make?)
              item('note-make-tally', Icons.bar_chart, t.makeTally, make),
          if (list?.make case final make?)
            item('note-make-checklist', Icons.checklist, t.makeChecklist, make),
          if (list?.makeShopping case final make?)
            item(
              'note-make-shopping',
              Icons.shopping_cart_outlined,
              t.makeShoppingList,
              make,
            ),
          if (list?.onAgenda case final agenda?)
            choice(
              'note-show-on-agenda',
              Icons.today_outlined,
              t.checklistShowOnAgenda,
              listOnAgendaOptions(t),
              agenda.shows,
              agenda.choose,
              (value) => 'note-show-on-agenda-${value.name}',
            ),
          if (list?.toPlain case final plain?)
            item('note-to-plain', Icons.notes, t.checklistToPlain, plain),
        ];
        final add = <PopupMenuEntry<VoidCallback>>[
          if (schedule != null)
            for (final spawn in spawns)
              drawn(
                'note-spawn-${spawn.name}',
                switch (spawn) {
                  Spawn.remind => const Icon(Icons.notifications_outlined),
                  Spawn.frog => const FrogIcon(size: 24),
                  Spawn.session => const Icon(Icons.event_repeat),
                },
                switch (spawn) {
                  Spawn.remind => t.remindMe,
                  // A Frog is made at once, nothing asked.
                  Spawn.frog => t.frog,
                  Spawn.session => t.spawnSession,
                },
                () => schedule(spawn),
              ),
          if (actions.onAmend case final amend?)
            item('note-amend', Icons.post_add, t.addAPart, amend),
          if (tally == true)
            if (actions.onAddEntry case final add?)
              item('note-add-entry', Icons.add_chart, t.addTallyEntry, add),
        ];
        final share = <PopupMenuEntry<VoidCallback>>[
          if (actions.onSend case final send?)
            item('note-send', Icons.send_outlined, t.sendToPerson, send),
          if (actions.onShare case final share?)
            item('note-share', Icons.share_outlined, t.shareToApp, share),
          if (actions.onCopy case final copy?)
            item('note-copy', Icons.copy_outlined, t.copyText, copy),
          if (actions.onExportPack case final pack?)
            item('note-pack', Icons.inventory_2_outlined, t.exportAsPack, pack),
          if (actions.onExportAxt case final axt?)
            item('note-axt', Icons.upload_file_outlined, t.exportAsAxt, axt),
          if (calendar != null && calendar.add.isNotEmpty)
            item(
              'note-calendar',
              Icons.event_outlined,
              t.addToCalendar,
              () => runCalendarChoice(button, calendar.add),
            ),
          if (calendar?.file case final file?)
            item(
              'note-calendar-file',
              Icons.share_outlined,
              file.label,
              file.run,
            ),
        ];
        final tidy = <PopupMenuEntry<VoidCallback>>[
          if (onMerge case final merge?)
            item('note-merge', Icons.call_merge, t.mergeInto, merge),
          if (addToShopping case (:final label, :final run))
            item('note-add-to-shopping', Icons.add_shopping_cart, label, run),
          if (list?.uncheckAll case final uncheck?)
            item(
              'note-uncheck-all',
              Icons.check_box_outline_blank,
              t.checklistUncheckAll,
              uncheck,
            ),
          if (actions.onDelete case final delete?)
            item('note-delete', Icons.delete_outline, t.moveToTrash, delete),
          for (final removal in actions.removals?.call() ?? <MediaRemoval>[])
            PopupMenuItem(
              key: ValueKey('note-remove-${removal.hash}'),
              value: removal.run,
              child: Row(
                children: [
                  Icon(switch (removal.kind) {
                    RemovedMedia.photo => Icons.hide_image_outlined,
                    RemovedMedia.recording => Icons.mic_off_outlined,
                    RemovedMedia.file => Icons.link_off,
                  }),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(switch (removal.kind) {
                          RemovedMedia.photo => t.removePhotoKeepText,
                          RemovedMedia.recording => t.removeRecording,
                          RemovedMedia.file => t.removeFileKeepText,
                        }),
                        // Which one, when there are several; a recording
                        // without a Transcript has no words to show.
                        if (removal.text.trim() case final said
                            when said.isNotEmpty)
                          Text(
                            said.split('\n').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(button).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(button)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ];
        PopupMenuItem<VoidCallback> group(
          String key,
          IconData icon,
          String label,
          List<PopupMenuEntry<VoidCallback>> entries,
        ) => groupMenuItem(
          key: ValueKey(key),
          icon: Icon(icon),
          label: label,
          value: () => unawaited(openMenuGroup(button, entries)),
        );
        return [
          if (actions.onEdit case final edit?) ...[
            item('note-edit', Icons.edit_outlined, t.edit, edit),
            const PopupMenuDivider(),
          ],
          if (thisNote.isNotEmpty)
            group(
              'note-group-this-note',
              Icons.tune,
              t.editorGroupThisNote,
              thisNote,
            ),
          if (add.isNotEmpty) group('note-group-add', Icons.add, t.add, add),
          if (share.isNotEmpty)
            group('note-group-share', Icons.share_outlined, t.share, share),
          if (tidy.isNotEmpty)
            group(
              'note-group-tidy',
              Icons.cleaning_services_outlined,
              t.editorGroupTidy,
              tidy,
            ),
        ];
      },
    );
  }
}

/// The menu entry that switches Show ticks of a Note on and off, [ticks]
/// telling whether it is on (ADR 0035): its words, and the switch below
/// them.
PopupMenuItem<VoidCallback> showTicksItem(
  BuildContext context,
  ({bool on, VoidCallback toggle}) ticks,
) => _switchItem(
  const ValueKey('note-show-ticks'),
  Icons.history_toggle_off,
  context.t.boxShowTicks,
  ticks,
);

/// A menu entry with its icon and words, and the switch below them.
PopupMenuItem<VoidCallback> _switchItem(
  Key key,
  IconData icon,
  String label,
  ({bool on, VoidCallback toggle}) state,
) => PopupMenuItem(
  key: key,
  value: state.toggle,
  child: Semantics(
    toggled: state.on,
    child: Row(
      children: [
        Icon(icon),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label),
              ExcludeSemantics(
                child: IgnorePointer(
                  child: Switch(value: state.on, onChanged: (_) {}),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  ),
);

/// Another person's Profile on a card, picture and name, opening their
/// Profile (#52) with room around it for a finger. It follows their
/// Profile and the user's Override as they change, as the writer of the
/// Note [noteId] is shown ([People.authorOf]).
class _AuthorLine extends StatefulWidget {
  final String noteId;

  /// The writer as the card was read.
  final Profile author;

  const _AuthorLine({required this.noteId, required this.author});

  @override
  State<_AuthorLine> createState() => _AuthorLineState();
}

class _AuthorLineState extends State<_AuthorLine> {
  Store? _store;
  late Profile? _author = widget.author;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = PersonScope.of(context)?.store;
    if (store == _store) return;
    _store?.removeProfileListener(_changed);
    _store = store?..addProfileListener(_changed);
  }

  @override
  void didUpdateWidget(_AuthorLine old) {
    super.didUpdateWidget(old);
    _author = widget.author;
  }

  @override
  void dispose() {
    _store?.removeProfileListener(_changed);
    super.dispose();
  }

  void _changed() {
    final store = _store;
    if (!mounted || store == null) return;
    setState(() => _author = store.authorOf(widget.noteId));
  }

  @override
  Widget build(BuildContext context) {
    final author = _author;
    if (author == null) return const SizedBox.shrink();
    final t = context.t;
    final id = author.id;
    final name = profileDisplayName(t, author.name);
    final opens = canOpenPerson(context, id);
    final line = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ProfileAvatar(key: const ValueKey('author'), profile: author, size: 24),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            name,
            key: const ValueKey('author-name'),
            style: Theme.of(context).textTheme.labelLarge,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    return Semantics(
      label: t.authorPicture(name),
      image: !opens,
      button: opens,
      excludeSemantics: true,
      onTap: opens ? () => openPerson(context, id) : null,
      child: !opens
          ? line
          : GestureDetector(
              key: const ValueKey('author-open'),
              behavior: HitTestBehavior.opaque,
              onTap: () => openPerson(context, id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: line,
              ),
            ),
    );
  }
}

/// The Capture Context of a Note or Section in its Captured dialog, one
/// line per thing known: the time; where it was, its Named Place, else
/// its coordinates; the app it was shared in from; the calendar events
/// running; the Bluetooth devices connected. Each detail in [removable]
/// ends in a Remove that calls [onRemove] (ADR 0037); the time has none.
/// Beside its text the same reads as one [CaptureLine] (#170).
class CaptureContextLines extends StatelessWidget {
  final CaptureContext capture;
  final DateFormat when;
  final Set<CapturedDetail> removable;
  final void Function(CapturedDetail detail)? onRemove;

  const CaptureContextLines({
    super.key,
    required this.capture,
    required this.when,
    this.removable = const {},
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final text = Theme.of(context).textTheme;
    final lines = <(IconData, String, CapturedDetail?)>[
      (Icons.schedule, when.format(capture.captured.toLocal()), null),
      if (capture.location != null)
        if (whereCaptured(capture) case final where?)
          (Icons.place_outlined, where, CapturedDetail.place),
      if (capture.sourceApp case final app?)
        (Icons.apps, t.contextSourceApp(app.name), CapturedDetail.app),
      if (capture.calendarEvents.isNotEmpty)
        (
          Icons.event_outlined,
          t.contextDuring(capture.calendarEvents.join(', ')),
          CapturedDetail.event,
        ),
      if (capture.bluetoothDevices.isNotEmpty)
        (
          Icons.bluetooth,
          t.contextBluetooth(capture.bluetoothDevices.join(', ')),
          CapturedDetail.device,
        ),
    ];
    final remove = onRemove;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (icon, line, detail)) in lines.indexed) ...[
          if (i > 0) const SizedBox(height: 4),
          if (remove != null && detail != null && removable.contains(detail))
            Row(
              children: [
                Icon(icon, size: 20, color: muted),
                const SizedBox(width: 8),
                Expanded(child: Text(line, style: text.bodyMedium)),
                Semantics(
                  label: t.removeCapturedLabel(detail.name),
                  excludeSemantics: true,
                  button: true,
                  onTap: () => remove(detail),
                  child: TextButton(
                    key: ValueKey('remove-captured-${detail.name}'),
                    onPressed: () => remove(detail),
                    child: Text(t.remove),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Icon(icon, size: 20, color: muted),
                const SizedBox(width: 8),
                Flexible(child: Text(line, style: text.bodyMedium)),
              ],
            ),
        ],
      ],
    );
  }
}

/// [capture] as one line read beside its text (#170): when, then where
/// (its Named Place, else its coordinates), the calendar events running,
/// the Bluetooth devices connected and the app it was shared in from,
/// joined by " · ". A part captured the same local day as the one
/// before it ([after]) shows only its time; another day the date too.
String captureLine(CaptureContext capture, DateFormat when, {DateTime? after}) {
  final at = capture.captured.toLocal();
  final before = after?.toLocal();
  final sameDay =
      before != null &&
      before.year == at.year &&
      before.month == at.month &&
      before.day == at.day;
  return [
    (sameDay ? DateFormat.Hm(when.locale) : when).format(at),
    ?whereCaptured(capture),
    if (capture.calendarEvents.isNotEmpty) capture.calendarEvents.join(', '),
    if (capture.bluetoothDevices.isNotEmpty)
      capture.bluetoothDevices.join(', '),
    ?capture.sourceApp?.name,
  ].join(' · ');
}

/// The Capture Context of a Note or Section under its text, in the
/// background (#170): its [captureLine], small and in the weak colour,
/// wrapping only where it must. A Section whose text was [edited] says
/// under it, the same way, when that was and, when known, who did it
/// ([editedBy], #183). With [onTap] it is a button that opens the
/// details, read as "Captured: …" with its line.
class CaptureLine extends StatelessWidget {
  final CaptureContext capture;
  final DateFormat when;

  /// When the part before it was captured; null for a Note's own.
  final DateTime? after;
  final DateTime? edited;
  final String? editedBy;
  final VoidCallback? onTap;

  const CaptureLine({
    super.key,
    required this.capture,
    required this.when,
    this.after,
    this.onTap,
  }) : edited = null,
       editedBy = null;

  /// The line of [section]: its Capture Context and when its text was
  /// edited, and by whom.
  CaptureLine.ofSection(
    Section section, {
    super.key,
    required this.when,
    this.after,
    this.onTap,
  }) : capture = section.context,
       edited = section.modified,
       editedBy = switch (section.editedBy?.name.trim()) {
         // A Profile without a name says nothing of who it is.
         final name? when name.isNotEmpty => name,
         _ => null,
       };

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final line = captureLine(capture, when, after: after);
    final at = edited;
    final by = editedBy;
    final tap = onTap;
    final shown = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Read once, as a badge is.
        if (tap == null)
          Text(line, style: style)
        else
          Semantics(
            button: true,
            label: t.settingBadgeLabel(t.capturedHeading, line),
            excludeSemantics: true,
            onTap: tap,
            child: Text(line, style: style),
          ),
        if (at != null)
          Padding(
            key: const ValueKey('section-edited'),
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              by == null
                  ? t.sectionEdited(when.format(at.toLocal()))
                  : t.sectionEditedBy(when.format(at.toLocal()), by),
              style: style,
            ),
          ),
      ],
    );
    if (tap == null) return shown;
    return InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: shown,
      ),
    );
  }
}

/// The compact view of a Note's card (#189), by its kind: a Checklist or
/// a Shopping List shows its name and how many of its Lines are open
/// ([list]), a Tally its name and each field's total today against its
/// target ([glance]), a Session its name, the next run of its Routines
/// and this week's runs Done and Missed ([glance], #191); a plain Note
/// its first line and the two lines after it; a Note without words its
/// photos and recordings. The kind and the glance are read when the Note
/// is, not while building.
class _CompactNote extends StatefulWidget {
  final Note note;
  final Widget? list;
  final NoteKind Function()? kind;
  final List<String> Function()? glance;

  /// How the boxes of the text are ticked; plain characters when null.
  final BoxTicking? ticking;

  const _CompactNote({
    required this.note,
    this.list,
    this.kind,
    this.glance,
    this.ticking,
  });

  @override
  State<_CompactNote> createState() => _CompactNoteState();
}

class _CompactNoteState extends State<_CompactNote> {
  NoteKind _kind = NoteKind.plain;
  List<String> _glance = const [];

  /// The Photo Text line a photo Note without words is named by
  /// (obf-1049); empty when it has none, or when it is named by a
  /// Transcript, which the card shows under its play button anyway.
  String _photoName = '';

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(_CompactNote old) {
    super.didUpdateWidget(old);
    // Its kind and its Tally's entries change without its text, so this
    // reads every time the card is built anew.
    _read();
  }

  void _read() {
    _kind = widget.kind?.call() ?? NoteKind.plain;
    _glance = widget.glance?.call() ?? const [];
    _photoName = _namedByPhoto(widget.note) ? widget.note.shownName : '';
  }

  /// Whether [note] has no words and goes by a Photo Text of a photo it
  /// still shows, which the card does not show otherwise; the Texts of
  /// recordings and of removed photos show on it already.
  static bool _namedByPhoto(Note note) {
    bool words(String? text) => text != null && text.trim().isNotEmpty;
    return !words(note.shownText) &&
        !note.recordings.any((hash) => words(note.transcripts[hash])) &&
        !note.removedRecordings.any((hash) => words(note.transcripts[hash])) &&
        note.photos.any((hash) => words(note.photoTexts[hash]));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final note = widget.note;
    final shown = note.shownText;
    // The places a search found in it (obf-1047).
    final found = FindScope.of(context, note.id, FindingPart.text, '');
    Widget marked(
      int start,
      int end, {
      Key? key,
      TextStyle? style,
      required int lines,
    }) => MarkedText(
      shown,
      key: key,
      format: note.textFormat,
      start: start,
      end: end,
      style: style,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      boxes: note.boxes,
      source: note.text,
      ticking: widget.ticking,
      language: note.codeLanguage,
      found: found,
    );
    final glance = [
      for (final (i, line) in _glance.indexed)
        Padding(
          key: ValueKey('card-glance-$i'),
          padding: const EdgeInsets.only(top: 4),
          child: Text(line, style: text.bodyMedium),
        ),
    ];
    if (_kind != NoteKind.plain) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (NoteKinds.name(shown) case final name when name.trim().isNotEmpty)
            marked(
              0,
              name.length,
              key: const ValueKey('card-name'),
              style: text.titleMedium,
              lines: 1,
            )
          else if (untitledList(t, _kind) case final untitled?)
            Text(
              untitled,
              key: const ValueKey('card-name'),
              style: text.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ?widget.list,
          ...glance,
        ],
      );
    }
    final (start, end) = NoteCard.firstLine(
      shown,
      formatted: note.textFormat == TextFormats.markdown,
    );
    final next = glance.isEmpty ? NoteCard.nextLines(shown, end) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A photo Note may have no words.
        if (shown.trim().isNotEmpty)
          marked(
            start,
            end,
            key: const ValueKey('note-first-line'),
            style: text.bodyLarge,
            lines: 1,
          ),
        if (next case (final from, final to))
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: marked(
              from,
              to,
              key: const ValueKey('note-next-lines'),
              style: text.bodyMedium,
              lines: 2,
            ),
          ),
        ...glance,
        // Without words it shows what it holds instead, named by the
        // first line of a photo's text when it has one.
        if (shown.trim().isEmpty) ...[
          if (_photoName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _photoName,
                key: const ValueKey('note-photo-name'),
                style: text.bodyLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (note.photos.isNotEmpty)
            // Not a sideways list: swipes on a card belong to the browser.
            Row(
              children: [
                for (final hash in note.photos.take(NoteCard.shownPhotos)) ...[
                  NotePhoto(key: ValueKey(hash), hash: hash, size: 64),
                  const SizedBox(width: 8),
                ],
                if (note.photos.length > NoteCard.shownPhotos)
                  Text(
                    t.morePhotos(note.photos.length - NoteCard.shownPhotos),
                    style: text.labelLarge,
                  ),
              ],
            ),
          if (note.recordings.isNotEmpty) ...[
            if (note.photos.isNotEmpty) const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final hash in note.recordings)
                  RecordingButton(
                    key: ValueKey(hash),
                    hash: hash,
                    noteId: note.id,
                  ),
              ],
            ),
            for (final hash in note.recordings)
              TranscriptText(
                key: ValueKey('transcript:$hash'),
                noteId: note.id,
                hash: hash,
                transcript: note.transcripts[hash],
              ),
          ],
          // Removed, the file shows no more; its text stays.
          for (final hash in note.removedRecordings)
            TranscriptText(
              key: ValueKey('transcript:$hash'),
              noteId: note.id,
              hash: hash,
              transcript: note.transcripts[hash],
            ),
          for (final hash in note.removedPhotos)
            PhotoText(
              key: ValueKey('ocr:$hash'),
              noteId: note.id,
              hash: hash,
              photoText: note.photoTexts[hash],
              compact: true,
            ),
          // Its files (#267): one alone is the card, titled by its name.
          for (final file in note.attachments) ...[
            AttachmentRow(
              key: ValueKey('file:${file.hash}'),
              file: file,
              large: note.aloneFile != null,
              noteId: note.id,
              text: note.attachmentTexts[file.hash],
            ),
            AttachmentText(
              file: file,
              text: note.attachmentTexts[file.hash],
              compact: true,
            ),
          ],
          for (final file in note.removedAttachments)
            AttachmentText(
              key: ValueKey('fileText:${file.hash}'),
              file: file,
              text: note.attachmentTexts[file.hash],
              compact: true,
            ),
        ],
      ],
    );
  }
}

/// The setting of this Device that keeps the description of the Note
/// [noteId] unfolded on its card (#189); nothing kept means folded.
String descriptionUnfoldedSetting(String noteId) =>
    'descriptionUnfolded:$noteId';

/// The whole of a Note in the detailed view: its text, photos and
/// recordings, then each Section under a tear line (#307) and its own
/// Capture Context. The Sections are read when the Note is, not while
/// building.
class _FullNote extends StatefulWidget {
  final Note note;
  final DateFormat when;
  final List<Section> Function()? sections;

  /// The Notes that link to it, after its Sections (obf-1035).
  final List<Note> linkedFrom;

  /// The Note's Checklist, under its text.
  final Widget? list;

  /// Reads the Note's kind (#188); a plain Note when null.
  final NoteKind Function()? kind;

  /// Reads what a Login shows under its name ([CardGlances]), its
  /// username and first address (obf-1195); unread for other kinds.
  final List<String> Function()? glance;

  /// How the boxes of the Note's text and of its Sections' are ticked.
  final BoxTicking Function(String entity, List<ShownBox> boxes)? boxes;

  /// Changes a table of the Note's text; never one of a Section's.
  final TableEditing? onTable;

  const _FullNote({
    required this.note,
    required this.when,
    this.sections,
    this.linkedFrom = const [],
    this.list,
    this.kind,
    this.glance,
    this.boxes,
    this.onTable,
  });

  @override
  State<_FullNote> createState() => _FullNoteState();
}

class _FullNoteState extends State<_FullNote> {
  List<Section> _sections = const [];
  NoteKind _kind = NoteKind.plain;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(_FullNote old) {
    super.didUpdateWidget(old);
    // Read again only when the Note was; its kind may change without its
    // text, as a Tally made of it.
    if (old.note != widget.note ||
        (old.sections == null) != (widget.sections == null)) {
      _read();
    } else {
      _readKind();
    }
  }

  void _read() {
    _sections = widget.sections?.call() ?? const [];
    _readKind();
  }

  /// A Login's username and first address (obf-1195); empty for any
  /// other kind.
  List<String> _login = const [];

  void _readKind() {
    _kind = widget.kind?.call() ?? NoteKind.plain;
    _login = _kind == NoteKind.login
        ? widget.glance?.call() ?? const []
        : const [];
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Whole(
          id: note.id,
          noteId: note.id,
          text: note.shownText,
          source: note.text,
          boxes: note.boxes,
          ticking: widget.boxes?.call(note.id, note.boxes),
          format: note.textFormat,
          language: note.codeLanguage,
          photos: note.photos,
          photoTexts: note.photoTexts,
          removedPhotos: note.removedPhotos,
          recordings: note.recordings,
          transcripts: note.transcripts,
          removedRecordings: note.removedRecordings,
          files: note.attachments,
          fileTexts: note.attachmentTexts,
          removedFiles: note.removedAttachments,
          aloneFile: note.aloneFile != null,
          list: _login.isEmpty
              ? widget.list
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, line) in _login.indexed)
                      Padding(
                        key: ValueKey('card-glance-$i'),
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          line,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ?widget.list,
                  ],
                ),
          onTable: widget.onTable,
          named: _kind != NoteKind.plain,
          untitled: untitledList(context.t, _kind),
        ),
        const SizedBox(height: 8),
        CaptureLine(
          key: ValueKey('captured-line:${note.id}'),
          capture: note.context,
          when: widget.when,
        ),
        for (final (i, section) in _sections.indexed)
          Column(
            key: ValueKey('section:${section.id}'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TearLine(),
              _Whole(
                id: section.id,
                noteId: note.id,
                text: section.shownText,
                source: section.text,
                boxes: section.boxes,
                ticking: widget.boxes?.call(section.id, section.boxes),
                format: section.textFormat,
                photos: section.photos,
                photoTexts: section.photoTexts,
                removedPhotos: section.removedPhotos,
                recordings: section.recordings,
                transcripts: section.transcripts,
                removedRecordings: section.removedRecordings,
                files: section.attachments,
                fileTexts: section.attachmentTexts,
                removedFiles: section.removedAttachments,
              ),
              const SizedBox(height: 8),
              CaptureLine.ofSection(
                section,
                key: ValueKey('captured-line:${section.id}'),
                when: widget.when,
                after: i == 0
                    ? note.captured
                    : _sections[i - 1].context.captured,
              ),
            ],
          ),
        // At its end, after the Sections (obf-1035).
        LinkedFrom(linking: widget.linkedFrom),
      ],
    );
  }
}

/// The text, photos and recordings of a Note or Section [id] in full:
/// each photo at full width, no taller than [NoteCard.photoHeight],
/// opening full screen on a tap, with its Photo Text under it; each
/// recording's play button with its Transcript; then the texts of the
/// photos and recordings removed while their texts stay.
class _Whole extends StatelessWidget {
  final String id;

  /// The Note it is of, for the playing bar (obf-1155).
  final String noteId;

  /// The text as it shows, its [boxes] in it, and as it is stored.
  final String text;
  final String source;
  final List<ShownBox> boxes;

  /// The format [text] is in: a formatted one is drawn formatted.
  final String format;
  final List<String> photos;
  final Map<String, String> photoTexts;
  final List<String> removedPhotos;
  final List<String> recordings;
  final Map<String, String> transcripts;
  final List<String> removedRecordings;

  /// Its files with their Attachment Texts, and those removed while their
  /// texts stay (#267); [aloneFile] when its one file is the card.
  final List<Attachment> files;
  final Map<String, String> fileTexts;
  final List<Attachment> removedFiles;
  final bool aloneFile;

  /// A Checklist's Lines, right under the text.
  final Widget? list;

  /// How the boxes of the text are ticked; plain characters when null.
  final BoxTicking? ticking;

  /// Changes a table of the text; it is only read when null.
  final TableEditing? onTable;

  /// Whether the text is a name and a description, of a Note of a kind
  /// (#188).
  final bool named;

  /// What a list without a name shows as its name ([untitledList]).
  final String? untitled;

  /// The language a Code text is coloured by (obf-1036).
  final String? language;

  const _Whole({
    required this.id,
    required this.noteId,
    required this.text,
    required this.source,
    required this.boxes,
    required this.format,
    required this.photos,
    required this.photoTexts,
    required this.removedPhotos,
    required this.recordings,
    required this.transcripts,
    required this.removedRecordings,
    this.files = const [],
    this.fileTexts = const {},
    this.removedFiles = const [],
    this.aloneFile = false,
    this.list,
    this.ticking,
    this.onTable,
    this.named = false,
    this.untitled,
    this.language,
  });

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge;
    final list = this.list;
    // The places a search found in it, a table holding one unfolded
    // (obf-1047).
    final found = FindScope.of(context, id, FindingPart.text, '');
    // A photo Note may have no words; a list without a name shows its
    // kind.
    final Widget? words = text.isEmpty && untitled == null
        ? null
        : named
        ? _NameAndDescription(
            noteId: id,
            text: text,
            source: source,
            boxes: boxes,
            format: format,
            ticking: ticking,
            onTable: onTable,
            untitled: untitled,
            photos: photos,
          )
        : MarkedText(
            text,
            format: format,
            style: style,
            boxes: boxes,
            source: source,
            ticking: ticking,
            tableEdit: onTable,
            language: language,
            rows: MarkedText.cardRows,
            found: found,
            unfoldAt: found?.unfoldAt,
            photos: photos,
          );
    // A photo placed in the text shows there (obf-1183), not again
    // beside it; its Photo Text stays.
    final beside = photosBesideText(format, source, photos);
    final parts = <Widget>[
      if (list == null)
        ?words
      // It keeps its own space: it is nothing on a Note that is none.
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [?words, list],
        ),
      for (final hash in photos)
        Column(
          key: ValueKey(hash),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (beside.contains(hash))
              NotePhoto(
                hash: hash,
                maxHeight: NoteCard.photoHeight,
                onTap: () => viewPhoto(context, hash),
              ),
            PhotoText(
              noteId: id,
              hash: hash,
              photoText: photoTexts[hash],
              labelled: true,
            ),
          ],
        ),
      // Removed, the file shows no more; its text stays.
      for (final hash in removedPhotos)
        PhotoText(
          key: ValueKey('ocr:$hash'),
          noteId: id,
          hash: hash,
          photoText: photoTexts[hash],
          labelled: true,
        ),
      for (final hash in recordings)
        Column(
          key: ValueKey(hash),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RecordingButton(hash: hash, noteId: noteId),
            TranscriptText(
              noteId: id,
              hash: hash,
              transcript: transcripts[hash],
              labelled: true,
            ),
          ],
        ),
      for (final hash in removedRecordings)
        TranscriptText(
          key: ValueKey('transcript:$hash'),
          noteId: id,
          hash: hash,
          transcript: transcripts[hash],
          labelled: true,
        ),
      for (final file in files)
        Column(
          key: ValueKey('file:${file.hash}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AttachmentRow(
              file: file,
              large: aloneFile,
              noteId: id,
              text: fileTexts[file.hash],
            ),
            AttachmentText(
              file: file,
              text: fileTexts[file.hash],
              labelled: true,
            ),
          ],
        ),
      for (final file in removedFiles)
        AttachmentText(
          key: ValueKey('fileText:${file.hash}'),
          file: file,
          text: fileTexts[file.hash],
          labelled: true,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, part) in parts.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          part,
        ],
      ],
    );
  }
}

/// The text of a Note of a kind in its detailed view (#188): its name as the
/// title, and its description under it, small and weak, folded to one
/// line until a tap unfolds it; a tap on the description folds or unfolds
/// it and nothing else, the card's own tap not included, and this Device
/// keeps it per Note (#189). [text] is the text as it shows, its [boxes] in
/// it, as [MarkedText] takes it.
class _NameAndDescription extends StatefulWidget {
  /// The Note whose fold this Device keeps.
  final String noteId;

  final String text;
  final String source;
  final List<ShownBox> boxes;
  final String format;
  final BoxTicking? ticking;
  final TableEditing? onTable;

  /// What shows as the name while it is blank ([untitledList]).
  final String? untitled;

  /// The Note's photos, which its text's images show (obf-1183).
  final List<String> photos;

  const _NameAndDescription({
    required this.noteId,
    required this.text,
    required this.source,
    required this.boxes,
    required this.format,
    this.ticking,
    this.onTable,
    this.untitled,
    this.photos = const [],
  });

  @override
  State<_NameAndDescription> createState() => _NameAndDescriptionState();
}

class _NameAndDescriptionState extends State<_NameAndDescription> {
  var _unfolded = false;

  /// Where the fold is kept: per Note in a setting of this Device (#189);
  /// it is only held while the card shows without one.
  Store? _store;

  String get _setting => descriptionUnfoldedSetting(widget.noteId);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = PersonScope.of(context)?.store;
    if (store == _store) return;
    _store = store;
    _unfolded = store?.localSetting(_setting) == 'true';
  }

  void _toggle() {
    setState(() => _unfolded = !_unfolded);
    final store = _store;
    if (store == null) return;
    _unfolded
        ? store.setLocalSetting(_setting, 'true')
        : store.removeLocalSetting(_setting);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final text = widget.text;
    final nameEnd = NoteKinds.name(text).length;
    final from = text.length - NoteKinds.description(text).length;
    final description = text.substring(from);
    final (start, end) = NoteCard.firstLine(description);
    final found = FindScope.of(context, widget.noteId, FindingPart.text, '');
    Widget part({required int start, int? end, TextStyle? style, int? lines}) =>
        MarkedText(
          text,
          format: widget.format,
          start: start,
          end: end,
          style: style,
          maxLines: lines,
          overflow: lines == null ? null : TextOverflow.ellipsis,
          boxes: widget.boxes,
          source: widget.source,
          ticking: widget.ticking,
          tableEdit: widget.onTable,
          rows: MarkedText.cardRows,
          found: found,
          unfoldAt: found?.unfoldAt,
          photos: widget.photos,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyedSubtree(
          key: const ValueKey('card-name'),
          child: switch (widget.untitled) {
            final untitled? when text.substring(0, nameEnd).trim().isEmpty =>
              Text(untitled, style: theme.textTheme.titleMedium),
            _ => part(
              start: 0,
              end: nameEnd,
              style: theme.textTheme.titleMedium,
            ),
          },
        ),
        if (description.trim().isNotEmpty)
          Semantics(
            key: const ValueKey('card-description'),
            container: true,
            button: true,
            hint: _unfolded ? t.noteDescriptionFold : t.noteDescriptionUnfold,
            // Its own tap, so the card's does not run too.
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: part(
                  start: _unfolded ? from : from + start,
                  end: _unfolded ? null : from + end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  lines: _unfolded ? null : 1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
