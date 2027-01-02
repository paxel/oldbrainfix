import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';

import 'covered_text.dart';
import 'l10n.dart';
import 'pictograms.dart';
import 'tally_entry_screen.dart';
import 'tally_view.dart';

/// A Tally a Session picked, as its row on the Agenda shows it: its Name
/// without its tags ([pickName], obf-1158) and the targets of its fields,
/// each with the field's name when it has more than one ("Push-ups 20
/// times"), and ` ×N` for its N sets while above 1 (obf-1159).
String pickText(
  AppLocalizations t,
  SessionPick pick,
  UnitSystem system,
  String decimal,
) {
  final name = pickName(t, pick.note);
  final aimed = [
    for (final field in pick.tally?.shown ?? const <TallyField>[])
      // A Check field has no target to show (obf-1381).
      if (field.target != null && !field.check) field,
  ];
  final targets = [
    for (final field in aimed)
      if (field.target case final target?)
        [
          if (aimed.length > 1) field.name,
          shownValue(target, field.unit, system, decimal),
        ].join(' '),
  ];
  final times = switch (pick.tally) {
    final tally? => tallySetsTimes(t, tally),
    null => '',
  };
  return targets.isEmpty ? '$name$times' : '$name ${targets.join(' · ')}$times';
}

/// The name a pick goes by (obf-1158): its Note's first line, the
/// Tally's Name, as it reads without its tags and their marks; what its
/// row shows ([noteText]) when no words are left of it, as the desktop's
/// `pick_name`.
String pickName(AppLocalizations t, Note? note) {
  if (note == null) return t.noteGone;
  final name = NoteKinds.name(note.shownText);
  final kept = StringBuffer();
  var at = 0;
  for (final tag in TagTree.tagsIn(note.textFormat, name)) {
    kept.write(name.substring(at, tag.start));
    at = tag.end;
  }
  kept.write(name.substring(at));
  final words = coveredVisible(
    note.textFormat,
    kept.toString(),
  ).trim().split(RegExp(r'\s+')).join(' ');
  return words.isEmpty ? noteText(t, note) : words;
}

/// Opens the entry form of [pick] of [today]: a new entry prefilled with
/// the targets, recorded for the Occurrence (ADR 0029), or, once it has
/// one, its latest entry to change. Should the pick have changed
/// meanwhile, such as by a sync, the entry still goes to its Tally, so
/// nothing typed is lost. Whether something was saved.
Future<bool> openPick(
  BuildContext context,
  Notes notes,
  SessionOccurrence today,
  SessionPick pick,
) {
  if (pick.entries.lastOrNull case final entry?) {
    return editTallyEntry(context, notes, pick.noteId, entry.id);
  }
  final store = notes.store;
  return recordTallyEntry(context, notes, pick.noteId, (values, more, line) {
    try {
      Sessions(store).record(
        today.session.id,
        today.occurrence,
        pick.noteId,
        values: values,
        more: more,
        line: line,
      );
    } on ArgumentError {
      Tallies(store).add(pick.noteId, values: values, more: more, line: line);
    }
  });
}

/// Whether this Device may open the entry form of [pick] of the Session
/// [sessionId]: record for it, or change the entry it has.
bool opensPick(Store store, String sessionId, SessionPick pick) {
  final note = pick.note;
  if (note == null || note.isTrashed || pick.tally == null) return false;
  if (pick.entries.lastOrNull case final entry?) {
    return store.mayChange(entry.id);
  }
  return store.mayCheckOff(sessionId) && store.mayWriteIn(pick.noteId);
}

/// The picks of a Session's Occurrence today, under its title on the
/// Agenda, in the order picked: each a line with its targets, struck
/// through once it has an entry, opening its entry form with [onOpen];
/// and under each without an entry "Another one" with [onAnother].
class SessionPicks extends StatelessWidget {
  final SessionOccurrence today;

  /// The text each pick shows, by its place: [pickText], or a masked
  /// one.
  final List<String> texts;

  /// Opens the entry form of the pick at a place; the line opens nothing
  /// when it returns null.
  final VoidCallback? Function(int index) onOpen;

  /// Swaps the pick at a place; no button when it returns null.
  final VoidCallback? Function(int index) onAnother;

  const SessionPicks({
    super.key,
    required this.today,
    required this.texts,
    required this.onOpen,
    required this.onAnother,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final text = Theme.of(context).textTheme;
    if (today.picks.isEmpty) {
      return Text(t.sessionNothingToPick, style: text.bodyMedium);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, pick) in today.picks.indexed) ...[
          InkWell(
            key: ValueKey('session-pick-${pick.noteId}'),
            borderRadius: BorderRadius.circular(8),
            onTap: onOpen(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(
                    pick.done
                        ? Icons.check_circle_outline
                        : Icons.radio_button_unchecked,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      texts[i],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                        decoration: pick.done
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // The control goes below its text.
          if (onAnother(i) case final another? when !pick.done)
            TextButton.icon(
              key: ValueKey('session-another-${pick.noteId}'),
              onPressed: another,
              icon: besideWords(context, const Icon(Icons.skip_next_outlined)),
              label: ActionWords(
                Icons.skip_next_outlined,
                Text(t.sessionAnother),
              ),
            ),
        ],
      ],
    );
  }
}
