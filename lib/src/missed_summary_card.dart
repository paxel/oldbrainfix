import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'agenda_group.dart';
import 'app_lock.dart';
import 'l10n.dart';
import 'look.dart';
import 'pictograms.dart';
import 'schedule_text.dart';
import 'tap_mark.dart';

/// The Missed Summary (CONTEXT.md) on top of the Agenda: each Routine
/// that Missed something since the user last tapped "seen", how often,
/// and its latest Missed Occurrences to check off late. It stays until
/// "seen" is tapped; opening the app never clears it. A Routine from a
/// locked Area set to Masked shows its masked text, still to check off.
class MissedSummaryCard extends StatelessWidget {
  /// How many Missed Occurrences of one Routine show to check off.
  static const shown = 3;

  final MissedSummary summary;

  /// Whether a Routine shows Masked; none does when not given.
  final bool Function(Routine routine)? masks;

  /// Checks off [occurrence] of [routine] as Done, late.
  final void Function(Routine routine, Occurrence occurrence) onCheck;

  /// Whether [occurrence] of [routine] shows ticked, struck through, as
  /// tapped while its save waits (#338); none does when not given.
  final bool Function(Routine routine, Occurrence occurrence)? ticked;
  final VoidCallback onSeen;

  /// The Missed Occurrence a notification tap asked for (obf-1039), by
  /// its Routine's id and its key: it shows marked, and [markKey] finds
  /// it to scroll it into view.
  final ({String routineId, String occurrenceKey})? marked;
  final GlobalKey? markKey;

  const MissedSummaryCard({
    super.key,
    required this.summary,
    this.masks,
    required this.onCheck,
    this.ticked,
    required this.onSeen,
    this.marked,
    this.markKey,
  });

  /// [row] of [occurrence] of [routine], marked when it is [marked].
  Widget _markedIf(Routine routine, Occurrence occurrence, Widget row) {
    if (marked != (routineId: routine.id, occurrenceKey: occurrence.key)) {
      return row;
    }
    return KeyedSubtree(
      key: markKey,
      child: AgendaMark(radius: 8, child: row),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Embossed(
        strong: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.cancel, color: scheme.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t.missedTitle, style: text.titleMedium)),
                ],
              ),
              for (final missed in summary.routines) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '${switch (missed.note) {
                      _ when masks?.call(missed.routine) ?? false => maskedText(t, locale, missed.routine),
                      final note? => noteText(t, note).trim().split('\n').first,
                      null => t.noteGone,
                    }}'
                    ' · ${t.missedTimes(missed.count)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyLarge,
                  ),
                ),
                for (final (:occurrence, missedAt: _) in missed.missed.take(
                  shown,
                ))
                  if (ticked?.call(missed.routine, occurrence) ?? false
                      case final done)
                    _markedIf(
                      missed.routine,
                      occurrence,
                      Row(
                        children: [
                          Checkbox(
                            value: done,
                            semanticLabel: t.markDone,
                            onChanged: markedChange(
                              context,
                              done
                                  ? null
                                  : (_) => onCheck(missed.routine, occurrence),
                            ),
                          ),
                          // Wraps on a narrow phone rather than running off.
                          Expanded(
                            child: Text(
                              '${dayText(locale, occurrence.day)}  '
                              '${occurrenceTime(t, locale, occurrence)}',
                              style: done
                                  ? const TextStyle(
                                      decoration: TextDecoration.lineThrough,
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                if (missed.count > shown)
                  Padding(
                    padding: const EdgeInsets.only(left: 12, bottom: 4),
                    child: Text(
                      t.missedMore(missed.count - shown),
                      style: text.bodySmall,
                    ),
                  ),
              ],
              // Below what it marks as seen (UI laws, "Dialogs and pages").
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: onSeen,
                  icon: besideWords(context, const Icon(Icons.done_all)),
                  label: ActionWords(Icons.done_all, Text(t.missedSeen)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
