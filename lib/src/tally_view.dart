import 'dates.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';

import 'announcements.dart';
import 'browser.dart';
import 'l10n.dart';
import 'look.dart';
import 'pictograms.dart';
import 'profile.dart';
import 'routine_editor_screen.dart';
import 'setting_badges.dart';
import 'tally_entry_screen.dart';
import 'tally_field_screen.dart';
import 'unit_system.dart';

/// The rule [rule] as the value icon of a field's rule badge (#192).
IconData tallyRuleIcon(TallyRule rule) => switch (rule) {
  TallyRule.sum => Icons.add_circle_outline,
  TallyRule.max => Icons.vertical_align_top,
};

/// The decimal sign of the app's language, for showing numbers.
String decimalSign(BuildContext context) =>
    NumberFormat.decimalPattern(Localizations.localeOf(context).toString())
        .symbols
        .DECIMAL_SEP;

/// [unit] as this Device shows it: a known one in [system], a typed one
/// as typed.
String shownUnit(String unit, UnitSystem system) =>
    TallyUnits.shownUnit(unit, system);

/// [base], stored in the base unit of [unit], as shown with its unit.
String shownValue(double base, String unit, UnitSystem system, String decimal) {
  final number = TallyUnits.formatShown(base, unit, system, decimal: decimal);
  final shown = shownUnit(unit, system);
  return shown.isEmpty ? number : '$number $shown';
}

/// [base] as typed into a field of [unit]: as shown, without the unit.
String typedValue(
  double? base,
  String unit,
  UnitSystem system,
  String decimal,
) => base == null
    ? ''
    : TallyUnits.formatShown(base, unit, system, decimal: decimal);

/// Puts the focus into the field of [node] and scrolls it into view, for
/// a field whose error text says what to fix.
void showField(FocusNode node) {
  node.requestFocus();
  if (node.context case final context?) {
    unawaited(Scrollable.ensureVisible(context, alignment: 0.2));
  }
}

/// Whose entries the table and the charts show in a Shared Area: the
/// user's own, everyone's or one person's, by the radio button's value.
abstract final class _Whose {
  static const mine = '';
  static const everyone = '*';

  static PersonFilter filter(String whose) => switch (whose) {
    mine => const PersonFilter(me: true),
    everyone => PersonFilter.everyone,
    final id => PersonFilter(people: {id}),
  };
}

/// An entry with who wrote it: null for the user's own (ADR 0017).
typedef _ShownEntry = ({TallyEntry entry, Profile? author, bool changes});

/// The name of [period] as a bar's length.
String tallyPeriodName(AppLocalizations t, TallyPeriod period) =>
    switch (period) {
      TallyPeriod.day => t.tallyPeriodDay,
      TallyPeriod.week => t.tallyPeriodWeek,
      TallyPeriod.month => t.tallyPeriodMonth,
      TallyPeriod.year => t.tallyPeriodYear,
    };

/// The setting of this Device that keeps all entries of the Tally of
/// [noteId] shown on its card (#190); nothing kept means folded after
/// [CardTally.shownEntries].
String tallyEntriesShownSetting(String noteId) => 'tallyEntriesShown:$noteId';

/// ` ×N` after a Tally's targets, its number of sets N (obf-1159), while
/// above 1; empty otherwise.
String tallySetsTimes(AppLocalizations t, Tally tally) =>
    tally.countsInSets ? ' ${t.tallySetsTimes(tally.sets)}' : '';

/// The person filter a Tally of [noteId] counts by unless one is picked:
/// the user's own entries in a Shared Area (ADR 0028), everyone's, which
/// are the user's own too, elsewhere. The compact view's totals and the
/// detailed view count alike (#190).
PersonFilter tallyDefaultFilter(Store store, String noteId) {
  final area = store.areaOf(noteId);
  return area != null && store.isShared(area)
      ? const PersonFilter(me: true)
      : PersonFilter.everyone;
}

/// What the Check field [field] of [tally] says of [entries]
/// (obf-1203): the day it was last ticked, "Last: 3 days ago", or "Not
/// yet", and how often it was ticked this calendar week, month and year,
/// weeks from [weekStart], each as of [now].
List<String> tallyCheckLines(
  AppLocalizations t,
  Tally tally,
  TallyField field,
  List<TallyEntry> entries,
  DateTime now, {
  required int weekStart,
}) {
  final last = tally.lastCheck(field.id, entries, now, deviceWallClock);
  final counts = tally.checkCounts(
    field.id,
    entries,
    now,
    deviceWallClock,
    weekStart: weekStart,
  );
  return [
    last == null ? t.tallyCheckNever : t.tallyCheckLast(last.daysAgo),
    t.tallyCheckCounts(counts.week, counts.month, counts.year),
  ];
}

/// The last three weeks of a Check field (obf-1375), as its grid shows
/// them: three rows of seven days from [first], the current week at the
/// bottom, and the days among them it was ticked on.
class TallyCheckWeeks {
  /// The Check field's id.
  final String fieldId;

  /// The first day of the top row, two weeks before this week's first.
  final Day first;

  final Day today;

  /// The days up to today it was ticked on, each once however often.
  final Set<Day> ticked;

  const TallyCheckWeeks({
    required this.fieldId,
    required this.first,
    required this.today,
    required this.ticked,
  });

  /// How many weeks the grid shows.
  static const weeks = 3;
}

/// The last three weeks of the Check field [field] of [tally] among
/// [entries] (obf-1375), as of [now], weeks from [weekStart]: counting
/// what [tallyCheckLines] counts, by the day each entry counts for, a
/// removed one never and one after today not yet.
TallyCheckWeeks tallyCheckWeeks(
  Tally tally,
  TallyField field,
  Iterable<TallyEntry> entries,
  DateTime now, {
  required int weekStart,
}) {
  final today = Day.today(now, deviceWallClock);
  final week = today.addDays(-((today.weekday - weekStart) % 7));
  final first = week.addDays(-7 * (TallyCheckWeeks.weeks - 1));
  final ticked = <Day>{};
  // A tick is a value above 0, as the core's counts take it.
  for (final entry in field.check ? entries : const <TallyEntry>[]) {
    if (entry.isTrashed) continue;
    final micro = tally.countedMicro(entry, field.id);
    if (micro == null || micro <= 0) continue;
    final day = Day.today(entry.at, deviceWallClock);
    if (first <= day && day <= today) ticked.add(day);
  }
  return TallyCheckWeeks(
    fieldId: field.id,
    first: first,
    today: today,
    ticked: ticked,
  );
}

/// A Check field's last three weeks (obf-1375), in place of a chart for
/// every bar length: a row of the weekdays' letters in the app's language,
/// then a row per week from the first day of the week, the current one at
/// the bottom; an X on each day it was ticked, however often, the days
/// still to come empty and dimmed, today outlined. It only shows: a tap
/// does nothing.
class TallyCheckGrid extends StatelessWidget {
  final TallyCheckWeeks weeks;

  /// How wide the grid gets at most, so a wide screen keeps its days
  /// small.
  static const maxWidth = 320.0;

  /// How tall a day is.
  static const height = 32.0;

  const TallyCheckGrid({super.key, required this.weeks});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    // Sunday first, as DateTime.weekday % 7 counts.
    final letters = MaterialLocalizations.of(context).narrowWeekdays;
    final weekday = DateFormat.E(locale);
    String label(Day day, {required bool ticked, required bool coming}) {
      final date =
          '${weekday.format(day.wall)} '
          '${shortDayInWords(locale, day, weeks.today)}';
      if (coming) return date;
      return ticked
          ? t.tallyCheckDayTicked(date)
          : t.tallyCheckDayNotTicked(date);
    }

    // The day i days after the grid's first.
    Widget cell(int i) {
      final day = weeks.first.addDays(i);
      final ticked = weeks.ticked.contains(day);
      final coming = day > weeks.today;
      return TallyCheckDay(
        key: ValueKey('check-grid-${weeks.fieldId}-$day'),
        ticked: ticked,
        today: day == weeks.today,
        coming: coming,
        label: label(day, ticked: ticked, coming: coming),
      );
    }

    return Align(
      key: ValueKey('check-grid-${weeks.fieldId}'),
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Text(
                        letters[weeks.first.addDays(i).weekday % 7],
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (var row = 0; row < TallyCheckWeeks.weeks; row++)
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(child: cell(row * 7 + i)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// A day of [TallyCheckGrid] (obf-1375): an X when [ticked], outlined
/// when [today], empty and dimmed when [coming]; read out as [label].
class TallyCheckDay extends StatelessWidget {
  final bool ticked;
  final bool today;
  final bool coming;
  final String label;

  const TallyCheckDay({
    super.key,
    required this.ticked,
    required this.today,
    required this.coming,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        height: TallyCheckGrid.height,
        margin: const EdgeInsets.all(2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: coming ? null : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
          border: today
              ? Border.all(color: scheme.primary, width: 2)
              : coming
              ? Border.all(color: scheme.outlineVariant)
              : null,
        ),
        child: ticked
            ? Icon(Icons.close, size: 20, color: scheme.primary)
            : null,
      ),
    );
  }
}

/// The setup of a Note's Tally in its editor (#190), nothing while the
/// Note is no Tally: the Tally's own settings as badges (#264), the length
/// of a bar of its charts, only while it has a number field shown that
/// counts values of its own, as nothing else reads it (obf-1375), and
/// whether it counts in sets; then a row per
/// field, its name and its settings as badges as on the New Tally page
/// (#161), how several sets or entries in a bar count, its unit and its
/// target, a Check field its kind only (obf-1381), a field that counted
/// sets as a multiplier did (#200) that it counts the sets of older
/// entries, "Hidden" while it is hidden; a tap on the
/// name or a badge opens the field's page for who may change the Note,
/// and "Add field" the page of a new one. The chart and the entries show
/// above it, in [EditorTally] (obf-1226). It follows the log as it
/// changes.
class TallySetup extends StatefulWidget {
  final Notes notes;
  final String noteId;

  const TallySetup({super.key, required this.notes, required this.noteId});

  @override
  State<TallySetup> createState() => _TallySetupState();
}

class _TallySetupState extends State<TallySetup> with ReloadsOnLogChange {
  late final _tallies = Tallies(widget.notes.store);
  late UnitSystem _system;
  Tally? _tally;

  @override
  Store get log => widget.notes.store;

  @override
  void reloadLog() => setState(_load);

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _system = deviceUnitSystem(widget.notes.store);
    _tally = _tallies.byNote(widget.noteId);
  }

  Future<void> _openField(String? fieldId) async {
    await openTallyField(context, widget.notes, widget.noteId, fieldId);
    if (!mounted) return;
    setState(_load);
  }

  /// The length of a bar: a dialog of the four lengths, the one chosen
  /// written at once.
  Future<void> _pickBar(Tally tally) => showDialog<void>(
    context: context,
    builder: (context) {
      final t = context.t;
      return BadgeDialog(
        setting: t.tallyPeriod,
        icon: Icons.stacked_bar_chart,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t.tallyBarHint),
            RadioColumn<TallyPeriod>(
              key: const ValueKey('tally-bar'),
              value: tally.bar,
              onChanged: (bar) {
                _tallies.setBar(widget.noteId, bar);
                Navigator.of(context).pop();
              },
              options: [
                for (final period in TallyPeriod.values)
                  RadioOption(
                    key: ValueKey('tally-bar-${period.name}'),
                    value: period,
                    title: Text(tallyPeriodName(t, period)),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  ).then((_) => mounted ? setState(_load) : null);

  /// How many sets a new entry starts with (obf-1159): a dialog with a
  /// stepper, each step written at once.
  Future<void> _pickSets(Tally tally) => showDialog<void>(
    context: context,
    builder: (context) {
      final t = context.t;
      return BadgeDialog(
        setting: t.tallySets,
        icon: Icons.filter_3_outlined,
        content: StatefulBuilder(
          builder: (context, setDialogState) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t.tallySetsDetail),
              const SizedBox(height: 8),
              CountStepper(
                key: const ValueKey('tally-sets'),
                value: _tallies.byNote(widget.noteId)?.sets ?? tally.sets,
                max: TallyKeys.maxSets,
                onChanged: (sets) =>
                    setDialogState(() => _tallies.setSets(widget.noteId, sets)),
              ),
            ],
          ),
        ),
      );
    },
  ).then((_) => mounted ? setState(_load) : null);

  Widget _fieldRow(Tally tally, TallyField field, String decimal) {
    final t = context.t;
    final unit = shownUnit(field.unit, _system);
    final target = field.target;
    final countsSets = field.multiplies != null;
    final open = widget.notes.store.mayChange(field.noteId)
        ? () => _openField(field.id)
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: ValueKey('tally-field-${field.id}'),
            onTap: open,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                field.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (field.check)
                SettingBadge(
                  key: ValueKey('tally-setup-kind-${field.id}'),
                  setting: t.tallyFieldKind,
                  icon: Icons.check_box_outlined,
                  value: t.tallyFieldKindCheck,
                  onTap: open == null ? null : (_) => open(),
                ),
              if (countsSets)
                SettingBadge(
                  key: ValueKey('tally-setup-counts-sets-${field.id}'),
                  setting: t.tallyCountsInSets,
                  icon: Icons.filter_3_outlined,
                  value: t.tallySetCounter,
                ),
              // A field counting sets counts no value: no rule, no target.
              if (!countsSets && !field.check)
                SettingBadge(
                  key: ValueKey('tally-setup-rule-${field.id}'),
                  setting: t.tallyRule,
                  icon: Icons.functions,
                  value: field.rule == TallyRule.sum
                      ? t.tallyRuleSumShort
                      : t.tallyRuleMaxShort,
                  valueIcon: tallyRuleIcon(field.rule),
                  onTap: open == null ? null : (_) => open(),
                ),
              if (!field.check)
                SettingBadge(
                  key: ValueKey('tally-setup-unit-${field.id}'),
                  setting: t.tallyUnit,
                  icon: Icons.straighten,
                  value: unit.isEmpty ? t.tallyNoUnit : unit,
                  onTap: open == null ? null : (_) => open(),
                ),
              // A Check field shows its ticked days, never a target
              // (obf-1381).
              if (!countsSets && !field.check)
                SettingBadge(
                  key: ValueKey('tally-setup-target-${field.id}'),
                  setting: t.tallyTargetBadge,
                  icon: Icons.track_changes,
                  value: target == null
                      ? t.tallyNoTarget
                      : '${shownValue(target, field.unit, _system, decimal)}'
                            '${tallySetsTimes(t, tally)}',
                  onTap: open == null ? null : (_) => open(),
                ),
              if (field.hidden)
                SettingBadge(
                  key: ValueKey('tally-setup-hidden-${field.id}'),
                  setting: t.tallyHideField,
                  icon: Icons.visibility_off_outlined,
                  value: t.tallyFieldHidden,
                  valueIcon: switchIcon(true),
                  onTap: open == null ? null : (_) => open(),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tally = _tally;
    if (tally == null) return const SizedBox.shrink();
    final t = context.t;
    final decimal = decimalSign(context);
    final changes = widget.notes.store.mayChange(widget.noteId);
    // In the card of the Note, under its name (obf-1071).
    return Padding(
      key: const ValueKey('tally-fields'),
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.tallyFields, style: sectionHeading(context)),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // Only charts and totals of number fields count per bar;
                  // a Check field shows its grid for every length
                  // (obf-1375).
                  if (tally.numbers.isNotEmpty)
                    SettingBadge(
                      key: const ValueKey('tally-setup-bar'),
                      setting: t.tallyPeriod,
                      icon: Icons.stacked_bar_chart,
                      value: tallyPeriodName(t, tally.bar),
                      onTap: changes ? (_) => _pickBar(tally) : null,
                    ),
                  SettingBadge(
                    key: const ValueKey('tally-setup-sets'),
                    setting: t.tallySets,
                    icon: Icons.filter_3_outlined,
                    value: '${tally.sets}',
                    onTap: changes ? (_) => _pickSets(tally) : null,
                  ),
                ],
              ),
            ),
            for (final field in tally.fields) _fieldRow(tally, field, decimal),
            if (widget.notes.store.mayChange(widget.noteId))
              OutlinedButton.icon(
                key: const ValueKey('tally-add-field'),
                onPressed: () => _openField(null),
                icon: besideWords(context, const Icon(Icons.playlist_add)),
                label: ActionWords(Icons.playlist_add, Text(t.tallyAddField)),
              ),
          ],
        ),
      ),
    );
  }
}

/// A Tally on its Note's detailed card (#190) and in its editor above the
/// setup (obf-1226), nothing while the Note is
/// no Tally: "Add entry" for who may add one; in a Shared Area the choice
/// of whose entries show, the user's own by default; one chart per number
/// field shown but those counting sets, a bar per the Tally's bar length
/// (#264), and per Check field when it was last ticked and how often this
/// week, month and year (obf-1203) over its last three weeks as a grid
/// for every bar length (obf-1375), of the entries shown; the entries, newest first, each
/// with its ticks and its sets, the latest [shownEntries] and the older folded under
/// how many they are until a tap shows them, kept per Note on this
/// Device; each tapped to edit it and long-pressed for a menu at the
/// finger; and a folded "Removed entries" with Restore, closed until
/// opened, remembered on this Device. It reads the Tally when the card is
/// built anew and after a change of its own, never while building.
class CardTally extends StatefulWidget {
  final Notes notes;
  final String noteId;

  /// How many entries show before the older ones fold.
  static const shownEntries = 5;

  const CardTally({super.key, required this.notes, required this.noteId});

  @override
  State<CardTally> createState() => _CardTallyState();
}

class _CardTallyState extends State<CardTally> {
  /// The local setting that keeps "Removed entries" open.
  static const _removedOpenKey = 'tallyRemovedOpen';

  late final _tallies = Tallies(widget.notes.store);
  late UnitSystem _system;
  Tally? _tally;
  var _shared = false;
  var _whose = _Whose.mine;
  var _allShown = false;
  List<_ShownEntry> _entries = const [];
  List<_ShownEntry> _removed = const [];

  /// The other people who wrote entries, for "Show entries".
  List<Profile> _authors = const [];
  Map<String, List<TallyBucket>> _charts = const {};

  /// What each Check field says of the entries shown (obf-1203), by
  /// field id.
  Map<String, List<String>> _checks = const {};

  /// Each Check field's last three weeks of the entries shown (obf-1375),
  /// by field id.
  Map<String, TallyCheckWeeks> _weeks = const {};

  /// The app's language and the day weeks start on (obf-1376); null
  /// until the card knows them.
  AppLocalizations? _t;
  var _weekStart = DateTime.monday;
  late bool _removedOpen =
      widget.notes.store.localSetting(_removedOpenKey) == 'true';

  Store get _store => widget.notes.store;

  @override
  void initState() {
    super.initState();
    final store = _store;
    final area = store.areaOf(widget.noteId);
    _shared = area != null && store.isShared(area);
    // Outside a Shared Area every entry is the user's own.
    _whose = _shared ? _Whose.mine : _Whose.everyone;
    _allShown =
        store.localSetting(tallyEntriesShownSetting(widget.noteId)) == 'true';
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _t = context.t;
    _weekStart = weekStartOf(context);
    _summarise();
  }

  @override
  void didUpdateWidget(CardTally old) {
    super.didUpdateWidget(old);
    // The first day of the week may have changed meanwhile (obf-1376).
    _weekStart = weekStartOf(context);
    // An entry changes no Note, so this reads every time the card is
    // built anew.
    _load();
  }

  void _load() {
    final store = _store;
    _system = deviceUnitSystem(store);
    final tally = _tally = _tallies.byNote(widget.noteId);
    if (tally == null) return;
    _ShownEntry shown(TallyEntry entry) => (
      entry: entry,
      author: store.authorOf(entry.id),
      changes: store.mayChange(entry.id),
    );
    if (_shared) {
      final authors = <String, Profile>{};
      for (final entry in _tallies.entries(widget.noteId)) {
        if (store.authorOf(entry.id) case final author?) {
          authors.putIfAbsent(author.id, () => author);
        }
      }
      _authors = authors.values.toList();
      // The person picked may have no entries any more.
      if (_whose != _Whose.mine &&
          _whose != _Whose.everyone &&
          !authors.containsKey(_whose)) {
        _whose = _Whose.mine;
      }
    }
    final filter = _Whose.filter(_whose);
    _entries = [
      for (final entry in _tallies.entries(widget.noteId, filter: filter))
        shown(entry),
    ];
    // A Check field shows its last three weeks instead (obf-1375).
    _charts = {
      for (final field in tally.counting)
        if (!field.check)
          field.id: _tallies.chart(
            widget.noteId,
            field.id,
            deviceWallClock,
            filter: filter,
          ),
    };
    _summarise();
    // The last removed first.
    _removed =
        [
          for (final entry in _tallies.removedEntries(widget.noteId))
            shown(entry),
        ]..sort(
          (a, b) => (b.entry.trashed ?? b.entry.at).compareTo(
            a.entry.trashed ?? a.entry.at,
          ),
        );
  }

  /// Works out [_checks] and [_weeks] from the entries already read.
  void _summarise() {
    final (tally, t) = (_tally, _t);
    if (tally == null || t == null || tally.checks.isEmpty) {
      _checks = const {};
      _weeks = const {};
      return;
    }
    final entries = [for (final shown in _entries) shown.entry];
    final now = _store.clock();
    _checks = {
      for (final field in tally.checks)
        field.id: tallyCheckLines(
          t,
          tally,
          field,
          entries,
          now,
          weekStart: _weekStart,
        ),
    };
    _weeks = {
      for (final field in tally.checks)
        field.id: tallyCheckWeeks(
          tally,
          field,
          entries,
          now,
          weekStart: _weekStart,
        ),
    };
  }

  void _setWhose(String whose) => setState(() {
    _whose = whose;
    _load();
  });

  void _toggleAll() {
    final setting = tallyEntriesShownSetting(widget.noteId);
    setState(() => _allShown = !_allShown);
    _allShown
        ? _store.setLocalSetting(setting, 'true')
        : _store.removeLocalSetting(setting);
  }

  void _setRemovedOpen(bool open) {
    _removedOpen = open;
    _store.setLocalSetting(_removedOpenKey, '$open');
  }

  Future<void> _addEntry() async {
    await addTallyEntry(context, widget.notes, widget.noteId);
    if (!mounted) return;
    setState(_load);
  }

  Future<void> _editEntry(TallyEntry entry) async {
    await editTallyEntry(context, widget.notes, widget.noteId, entry.id);
    if (!mounted) return;
    setState(_load);
  }

  void _deleteEntry(TallyEntry entry) {
    final deleted = deleteTallyEntry(
      context,
      _tallies,
      entry.id,
      restored: () {
        if (mounted) setState(_load);
      },
    );
    if (deleted) setState(_load);
  }

  void _restore(TallyEntry entry) {
    _tallies.restoreEntry(entry.id);
    setState(_load);
  }

  /// A long press on an entry: Edit and Delete in a menu where the finger
  /// is, for who may change it.
  Future<void> _entryMenu(TallyEntry entry, Offset at) async {
    final t = context.t;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final run = await showMenu<Future<void> Function()>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          key: const ValueKey('tally-entry-edit'),
          value: () => _editEntry(entry),
          child: ActionRow(
            icon: const Icon(Icons.edit_outlined),
            words: Text(t.edit),
          ),
        ),
        PopupMenuItem(
          key: const ValueKey('tally-entry-delete'),
          value: () async => _deleteEntry(entry),
          child: ActionRow(
            icon: const Icon(Icons.delete_outline),
            words: Text(t.delete),
          ),
        ),
      ],
    );
    if (run == null || !mounted) return;
    await run();
  }

  /// What [entry] holds for the fields shown (#264): the Check fields it
  /// ticks, then how many sets it holds of the Tally's number while fewer
  /// ("2/3 sets", obf-1159), then its sets, each a line of its values one
  /// after the other, numbered while there are several ("1. Weight 60 kg
  /// · Reps 10").
  List<String> _values(Tally tally, TallyEntry entry, String decimal) {
    final ticked = [
      for (final field in tally.checks)
        if (entry.values.containsKey(field.id)) '✓ ${field.name}',
    ];
    final sets = [
      for (final set in tally.setsOf(entry))
        [
          for (final field in tally.numbers)
            if (set[field.id] case final value?)
              '${field.name} ${shownValue(value, field.unit, _system, decimal)}',
        ].join(' · '),
    ].where((line) => line.isNotEmpty).toList();
    // One holding no number, only ticks or a line, says nothing of its
    // sets.
    final held = tally.setsOf(entry).length;
    return [
      if (ticked.isNotEmpty) ticked.join(' · '),
      if (held > 0 && held < tally.sets)
        context.t.tallyEntrySets(held, tally.sets),
      if (sets.length == 1)
        sets.single
      else
        for (final (i, line) in sets.indexed) '${i + 1}. $line',
    ];
  }

  Widget _entryRow(
    Tally tally,
    _ShownEntry shown,
    DateFormat when,
    String decimal, {
    bool removed = false,
  }) {
    final t = context.t;
    final (:entry, :author, :changes) = shown;
    final lines = [
      if (author != null) profileDisplayName(t, author.name),
      ..._values(tally, entry, decimal),
      if (entry.line.isNotEmpty) entry.line,
    ];
    final tile = ListTile(
      key: ValueKey('tally-entry-${entry.id}'),
      contentPadding: EdgeInsets.zero,
      leading: author == null ? null : ProfileAvatar(profile: author, size: 32),
      title: Text(when.format(entry.at.toLocal())),
      subtitle: lines.isEmpty ? null : Text(lines.join('\n')),
      onTap: !removed && changes ? () => _editEntry(entry) : null,
    );
    if (removed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tile,
          // The control goes below its text.
          if (changes)
            TextButton.icon(
              key: ValueKey('tally-restore-${entry.id}'),
              onPressed: () => _restore(entry),
              icon: besideWords(context, const Icon(Icons.restore_from_trash)),
              label: ActionWords(Icons.restore_from_trash, Text(t.restore)),
            ),
        ],
      );
    }
    if (!changes) return tile;
    return GestureDetector(
      onLongPressStart: (details) => _entryMenu(entry, details.globalPosition),
      child: tile,
    );
  }

  /// A heading of a part of the card, a setting's or a chart's.
  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Text(text, style: sectionHeading(context)),
  );

  @override
  Widget build(BuildContext context) {
    final tally = _tally;
    if (tally == null) return const SizedBox.shrink();
    final t = context.t;
    final scheme = Theme.of(context).colorScheme;
    final decimal = decimalSign(context);
    final when = numericDate(Localizations.localeOf(context).toString())
        .add_Hm();
    final older = _entries.length - CardTally.shownEntries;
    final entries = older > 0 && !_allShown
        ? _entries.take(CardTally.shownEntries).toList()
        : _entries;
    return Material(
      key: const ValueKey('tally-card'),
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_store.mayWriteIn(widget.noteId))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const ValueKey('tally-add-entry'),
                  onPressed: _addEntry,
                  icon: besideWords(context, const Icon(Icons.add)),
                  label: ActionWords(Icons.add, Text(t.addTallyEntry)),
                ),
              ),
            ),
          if (_shared) ...[
            _heading(t.tallyShowEntries),
            RadioColumn<String>(
              key: const ValueKey('tally-whose'),
              value: _whose,
              onChanged: _setWhose,
              options: [
                RadioOption(
                  key: const ValueKey('tally-whose-mine'),
                  value: _Whose.mine,
                  title: Text(t.tallyEntriesMine),
                ),
                RadioOption(
                  key: const ValueKey('tally-whose-everyone'),
                  value: _Whose.everyone,
                  title: Text(t.tallyEntriesEveryone),
                ),
                for (final person in _authors)
                  RadioOption(
                    key: ValueKey('tally-whose-${person.id}'),
                    value: person.id,
                    title: Text(profileDisplayName(t, person.name)),
                    secondary: ProfileAvatar(profile: person, size: 24),
                  ),
              ],
            ),
          ],
          for (final field in tally.counting)
            Column(
              key: ValueKey('tally-chart-${field.id}'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _heading(switch (shownUnit(field.unit, _system)) {
                  '' => field.name,
                  final unit => '${field.name} ($unit)',
                }),
                for (final (i, line) in (_checks[field.id] ?? const []).indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      line,
                      key: ValueKey('tally-check-summary-$i-${field.id}'),
                    ),
                  ),
                if (!field.check)
                  TallyChart(
                    name: field.name,
                    buckets: _charts[field.id] ?? const [],
                    target: field.target,
                    period: tally.bar,
                    format: (value) =>
                        shownValue(value, field.unit, _system, decimal),
                  )
                // A Check field's last three weeks instead (obf-1375).
                else if (_weeks[field.id] case final weeks?)
                  TallyCheckGrid(weeks: weeks),
              ],
            ),
          Column(
            key: const ValueKey('tally-entries'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _heading(t.tallyEntries),
              if (entries.isEmpty) Text(t.tallyNoEntries),
              for (final shown in entries)
                _entryRow(tally, shown, when, decimal),
              // The older ones folded under the latest (#190).
              if (older > 0)
                Semantics(
                  button: true,
                  expanded: _allShown,
                  child: InkWell(
                    key: const ValueKey('tally-older'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: _toggleAll,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Icon(
                            _allShown ? Icons.expand_less : Icons.expand_more,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              t.tallyOlderEntries(older),
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (_removed.isNotEmpty)
            ExpansionTile(
              key: const ValueKey('tally-removed'),
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              leading: const Icon(Icons.delete_outline),
              title: Text(t.tallyRemovedEntries),
              initiallyExpanded: _removedOpen,
              onExpansionChanged: _setRemovedOpen,
              children: [
                for (final shown in _removed)
                  _entryRow(tally, shown, when, decimal, removed: true),
              ],
            ),
        ],
      ),
    );
  }
}

/// The Tally of [noteId] in its Note's editor (obf-1226): [CardTally]
/// above the setup, so a Tally opened from a link shows its latest
/// entries and its charts; read again as the log changes, so a bar length
/// or a field set up below shows in the charts at once.
class EditorTally extends StatefulWidget {
  final Notes notes;
  final String noteId;

  const EditorTally({super.key, required this.notes, required this.noteId});

  @override
  State<EditorTally> createState() => _EditorTallyState();
}

class _EditorTallyState extends State<EditorTally> with ReloadsOnLogChange {
  late final _tallies = Tallies(widget.notes.store);

  /// Whether the Note is a Tally, for the space above the setup.
  var _tally = false;

  /// The card as last read. The same widget while the log stays as it
  /// is, so the editor's rebuilds as the user types read nothing.
  late Widget _card;

  @override
  Store get log => widget.notes.store;

  @override
  void reloadLog() => setState(_load);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(EditorTally old) {
    super.didUpdateWidget(old);
    if (old.noteId != widget.noteId || old.notes != widget.notes) _load();
  }

  // A new card reads the Tally again.
  void _load() {
    _tally = _tallies.byNote(widget.noteId) != null;
    _card = CardTally(notes: widget.notes, noteId: widget.noteId);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: _tally ? 16 : 0),
    child: _card,
  );
}

/// Removes the entry [id] without asking and offers to undo it at the
/// top (#268); whether it went. It can also be restored under "Removed
/// entries"; the undo restores it and then runs [restored].
bool deleteTallyEntry(
  BuildContext context,
  Tallies tallies,
  String id, {
  VoidCallback? restored,
}) {
  final entry = tallies.entryById(id);
  if (entry == null || entry.isTrashed) return false;
  if (!tallies.store.mayChange(id)) return false;
  tallies.trashEntry(id);
  AnnouncementsScope.of(context)?.offerUndo(context.t.undoEntryDeleted, () {
    // Restored under "Removed entries" meanwhile, or taken by a sync.
    if (tallies.entryById(id)?.isTrashed != true) return;
    if (!tallies.store.mayChange(id)) return;
    tallies.restoreEntry(id);
    restored?.call();
  });
  return true;
}

/// One field's chart (#264): a slim bar of a fixed width per day, week,
/// month or year, with gaps, the newest on the right and as many of the
/// latest as fit the width, never scrolled sideways (a horizontal swipe
/// only navigates; older values are in the entries); the target per bar
/// as a thin line; under it the days the bars cover and the highest
/// bar's value.
class TallyChart extends StatelessWidget {
  /// The field's name, for the chart's label.
  final String name;
  final List<TallyBucket> buckets;
  final double? target;
  final TallyPeriod period;

  /// A value in the base unit as shown, with its unit.
  final String Function(double value) format;

  /// How wide a bar is, with the gap after it.
  static const slot = 12.0;

  /// How wide the gap after a bar is.
  static const gap = 4.0;

  /// How tall the bars are at most.
  static const height = 120.0;

  const TallyChart({
    super.key,
    required this.name,
    required this.buckets,
    required this.target,
    required this.period,
    required this.format,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (buckets.isEmpty) return Text(t.tallyChartEmpty);
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toString();
    final date = switch (period) {
      TallyPeriod.day || TallyPeriod.week => numericDate(locale),
      TallyPeriod.month => DateFormat.yMMM(locale),
      TallyPeriod.year => DateFormat.y(locale),
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final fit = math.max(1, (constraints.maxWidth / slot).floor());
        final shown = buckets.length <= fit
            ? buckets
            : buckets.sublist(buckets.length - fit);
        final values = [for (final bucket in shown) ?bucket.value];
        final highest = values.isEmpty ? null : values.reduce(math.max);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: t.tallyChartLabel(name, shown.length),
              child: SizedBox(
                height: height,
                width: double.infinity,
                child: CustomPaint(
                  painter: _BarsPainter(
                    values: [for (final bucket in shown) bucket.value],
                    target: target,
                    bar: scheme.primary,
                    line: scheme.tertiary,
                    axis: scheme.outlineVariant,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              t.tallyChartRange(
                date.format(shown.first.start.wall),
                date.format(shown.last.end.wall),
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (highest != null)
              Text(
                t.tallyChartHighest(format(highest)),
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        );
      },
    );
  }
}

/// Bars of [TallyChart.slot] from a zero line, the last at the right
/// edge, scaled to the largest of the values and the target, negative
/// ones below it.
class _BarsPainter extends CustomPainter {
  final List<double?> values;
  final double? target;
  final Color bar;
  final Color line;
  final Color axis;

  _BarsPainter({
    required this.values,
    required this.target,
    required this.bar,
    required this.line,
    required this.axis,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final all = [...values.whereType<double>(), ?target];
    final top = all.fold(0.0, math.max);
    final bottom = all.fold(0.0, math.min);
    final span = top - bottom;
    double y(double value) =>
        span == 0 ? size.height : size.height * (top - value) / span;
    final zero = y(0);
    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()
        ..color = axis
        ..strokeWidth = 1,
    );
    const slot = TallyChart.slot;
    final fill = Paint()..color = bar;
    for (final (i, value) in values.indexed) {
      if (value == null) continue;
      final right = size.width - (values.length - 1 - i) * slot;
      canvas.drawRect(
        Rect.fromLTRB(
          right - slot + TallyChart.gap,
          math.min(zero, y(value)),
          right,
          math.max(zero, y(value)),
        ),
        fill,
      );
    }
    if (target case final target?) {
      final at = y(target);
      canvas.drawLine(
        Offset(0, at),
        Offset(size.width, at),
        Paint()
          ..color = line
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.target != target ||
      old.bar != bar ||
      old.line != line ||
      old.axis != axis ||
      !_same(old.values, values);

  static bool _same(List<double?> a, List<double?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
