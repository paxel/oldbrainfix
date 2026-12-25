import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'l10n.dart';
import 'account_note_view.dart';
import 'app_lock.dart';
import 'bank_accounts_view.dart';
import 'dates.dart';
import 'login_view.dart';
import 'person_note_view.dart';
import 'routine_editor_screen.dart';
import 'schedule_text.dart';
import 'tally_view.dart';
import 'unit_system.dart';

/// What the compact view of a card shows under the Note's name (#189):
/// its [CardGlances] lines and, after the line at an index of `grids`,
/// that Check field's last three weeks (obf-1375).
typedef CardGlance = ({List<String> lines, Map<int, TallyCheckWeeks> grids});

/// What the compact view of a card says under the Note's name of its
/// Tally or of its Session (#189), read once per list: a Tally's
/// fields shown but those counting sets, each number field with its
/// total of the current bar of the Tally's bar length (#264), today's for
/// a day, and its target per bar ("Pages 30 / 50 pages"), of the user's
/// own entries in a Shared Area as its detailed view counts unless
/// another choice is picked (#190); a Check field with no total of a bar
/// (obf-1375), only when it was last ticked and how often this week,
/// month and year (obf-1203), then its last three weeks as a grid
/// (obf-1375); else of a
/// Session
/// Note (#191) the next run of any of its Routines neither Done nor
/// skipped nor in a pause (obf-1378) and how many runs of all of them were Done and skipped this
/// week (#269), weeks from
/// [weekStart], or without a Routine how many it picks; of a Login its
/// username and first address, never a secret (obf-1195); of a Person its
/// company and job title, birthday, first phone number and first email
/// address (obf-1241); of an Account its balance (obf-1245) and who
/// holds it (obf-1363). Nothing for
/// a Note that is none of them.
class CardGlances {
  final Store store;
  final AppLocalizations t;
  final String locale;

  /// The decimal sign of the app's language.
  final String decimal;

  /// The day weeks start on, `DateTime.monday` to `DateTime.sunday`.
  final int weekStart;

  /// The locked Areas closed now, whose Persons an Account's card does
  /// not name (obf-1363); every locked Area when not given.
  final Set<String>? closed;

  CardGlances(
    this.store, {
    required this.t,
    required this.locale,
    required this.decimal,
    required this.weekStart,
    this.closed,
  });

  /// The glances as [context] shows them: in its language, weeks from the
  /// first day of the week (obf-1376).
  factory CardGlances.inContext(BuildContext context, Store store) =>
      CardGlances(
        store,
        t: context.t,
        locale: Localizations.localeOf(context).toString(),
        decimal: decimalSign(context),
        weekStart: weekStartOf(context),
        closed: LockScope.of(context)?.closedAreas,
      );

  late final _tallies = Tallies(store);
  late final _routines = Routines(store);
  late final _sessions = Sessions(store);
  late final _logins = Logins(store);
  late final _persons = PersonNotes(store);
  late final _accounts = AccountNotes(store);
  late final _system = deviceUnitSystem(store);

  /// The lines of the Note [noteId]; with its [kind] as already read, a
  /// Login is told without reading its kind again.
  List<String> of(String noteId, {NoteKind? kind}) =>
      glance(noteId, kind: kind).lines;

  /// The lines of the Note [noteId] as [of] has them, with a Tally's Check
  /// fields' grids (obf-1375).
  CardGlance glance(String noteId, {NoteKind? kind}) {
    if (_tallies.byNote(noteId) case final tally?) {
      // Its entries read once for all its Check fields (obf-1203), not at
      // all for a Tally without one.
      final entries = tally.checks.isEmpty
          ? const <TallyEntry>[]
          : _tallies.entries(noteId, filter: tallyDefaultFilter(store, noteId));
      final now = store.clock();
      final lines = <String>[];
      final grids = <int, TallyCheckWeeks>{};
      for (final field in tally.counting) {
        // A Check field's grid is its view for every bar length: it is in
        // no total of a bar (obf-1375).
        if (!field.check) {
          lines.add(_fieldLine(tally, field));
          continue;
        }
        // Its name alone, so two Check fields are told apart.
        lines.add(field.name);
        lines.addAll(
          tallyCheckLines(t, tally, field, entries, now, weekStart: weekStart),
        );
        // The grid under its counts.
        grids[lines.length - 1] = tallyCheckWeeks(
          tally,
          field,
          entries,
          now,
          weekStart: weekStart,
        );
      }
      return (lines: lines, grids: grids);
    }
    return (
      lines: _lines(noteId, kind: kind),
      grids: const <int, TallyCheckWeeks>{},
    );
  }

  /// [of] for a Note that is no Tally.
  List<String> _lines(String noteId, {NoteKind? kind}) {
    final setup = _sessions.setupOf(noteId);
    if (setup == null) {
      // One read of its kind before the fields of a Login (obf-1195), a
      // Person (obf-1241) or an Account (obf-1245), none when the card
      // read it already.
      final shown = switch (kind) {
        final known? => known,
        null => switch (parseListKind(store.current(noteId, ChecklistKeys.kind))
            ?.list) {
          LoginKeys.login => NoteKind.login,
          PersonKeys.person => NoteKind.person,
          AccountKeys.account => NoteKind.account,
          _ => NoteKind.plain,
        },
      };
      return switch (shown) {
        NoteKind.login => switch (_logins.byNote(noteId)) {
          final login? => loginGlance(login),
          null => const [],
        },
        NoteKind.person => switch (_persons.byNote(noteId)) {
          final person? => personGlance(t, locale, person),
          null => const [],
        },
        NoteKind.account => switch (_accounts.byNote(noteId)) {
          final account? => accountGlance(
            t,
            decimal,
            account,
            _accounts.balance(noteId),
            holders: _accounts.holdersOf(
              noteId,
              closed: closed ?? closedAreasNow(store, null),
            ),
            today: account.card == null
                ? null
                : Day.today(store.clock(), deviceWallClock),
          ),
          null => const [],
        },
        _ => const [],
      };
    }
    final runs = _sessions.ofNote(noteId);
    // Without a Routine it runs never; its count says what it is.
    if (runs.isEmpty) return [t.sessionPicks(setup.count)];
    Occurrence? next;
    var done = 0;
    var skipped = 0;
    for (final run in runs) {
      final routine = run.routine;
      final history = _routines.history(
        routine,
        deviceWallClock,
        weekStart: weekStart,
      );
      done += history.thisWeek.done;
      skipped += history.thisWeek.skipped;
      // The Routine's own Occurrences, those Tomorrow added among them
      // (#269), without those in a pause (obf-1378).
      final upcoming = _routines.nextRunning(
        routine,
        history.today,
        64,
        deviceWallClock,
      );
      for (final occurrence in upcoming) {
        if (routine.doneAt(occurrence) == null &&
            routine.skippedAt(occurrence) == null) {
          if (next == null || occurrence.compareTo(next) < 0) {
            next = occurrence;
          }
          break;
        }
      }
    }
    return [
      if (next != null)
        t.sessionCardNext(
          '${dayText(locale, next.day)} ${occurrenceTime(t, locale, next)}',
        ),
      t.sessionCardWeek(done, skipped),
    ];
  }

  /// The number field [field]'s total of the current bar against its
  /// target, with the Tally's ` ×N` after it (obf-1159); never a Check
  /// field's (obf-1375).
  String _fieldLine(Tally tally, TallyField field) {
    final noteId = tally.noteId;
    final today = Day.today(store.clock(), deviceWallClock);
    final bars = _tallies.chart(
      noteId,
      field.id,
      deviceWallClock,
      filter: tallyDefaultFilter(store, noteId),
    );
    final last = bars.isEmpty ? null : bars.last;
    final total = last != null && last.start <= today && today <= last.end
        ? last.value ?? 0
        : 0.0;
    final target = field.target;
    return target == null
        ? t.tallyCardTotalOnly(
            field.name,
            shownValue(total, field.unit, _system, decimal),
          )
        : t.tallyCardTotal(
            field.name,
            typedValue(total, field.unit, _system, decimal),
            '${shownValue(target, field.unit, _system, decimal)}'
            '${tallySetsTimes(t, tally)}',
          );
  }
}
