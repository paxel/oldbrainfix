import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'agenda_reader.dart';
import 'alarm_sync.dart';
import 'app_lock.dart';
import 'areas_screen.dart';
import 'ask_screen.dart';
import 'big_screen.dart';
import 'browser.dart';
import 'browser_add.dart';
import 'capture_fan.dart';
import 'capture_screen.dart';
import 'grooming_screen.dart';
import 'home_pages.dart';
import 'imports_screen.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'place_names.dart';
import 'profile.dart';
import 'profile_screen.dart';
import 'routine_editor_screen.dart' show deviceWallClock, newReminder;
import 'run_over.dart';
import 'settings_screen.dart';
import 'spotlight.dart';
import 'sync_runner.dart';
import 'system_bars.dart';

/// The counts on the Dashboard's buttons (obf-1276), read at the log's
/// mark [seq].
class DashboardCounts {
  /// Today's Occurrences of Routines and Reminders neither Done nor
  /// skipped, as the Agenda lists them.
  final int dueToday;

  /// The Notes that are Unsorted.
  final int unsorted;

  /// The Persons ([PersonCards.persons]).
  final int people;

  /// The Accounts ([AccountNotes.accounts]).
  final int accounts;

  final int seq;

  const DashboardCounts({
    required this.dueToday,
    required this.unsorted,
    required this.people,
    required this.accounts,
    required this.seq,
  });
}

/// The Dashboard's counts of [store], with days as [wallClock] shows
/// them. Every Area counts, a locked one too: a number says nothing of
/// what the Notes hold.
DashboardCounts readDashboardCounts(Store store, WallClock wallClock) {
  final seq = store.currentSeq();
  final today = Routines(store).agenda(wallClock).todayRows;
  return DashboardCounts(
    dueToday: [
      for (final row in today)
        if (row.done == null && row.skipped == null) row,
    ].length,
    unsorted: Notes(store).unsortedCount(),
    people: PersonCards(store).persons().length,
    accounts: AccountNotes(store).accounts().length,
    seq: seq,
  );
}

/// Reads the counts where [reader] reads the Agenda: in an isolate of
/// their own beside the app, so no frame waits for them, or at once on
/// [store] in tests.
FutureOr<DashboardCounts> _readCounts(AgendaReader reader, Store store) =>
    switch (reader) {
      IsolateAgendaReader(:final path) => _isolated(store, path),
      _ => readDashboardCounts(store, deviceWallClock),
    };

// Top level, so the closure that crosses into the isolate holds only the
// path's store.
Future<DashboardCounts> _isolated(Store store, String path) => runIsolated(
  store,
  path,
  (own) => readDashboardCounts(own, deviceWallClock),
);

/// The start page (obf-1276): one swipe left of the Agenda, a button for
/// every place of the app, with a count where one says what waits. The
/// counts are read while it shows, beside the app, and again as the log
/// changes; until they are in, the buttons show none. Under them the
/// Quick section (obf-1277) has a button for each way to capture this
/// Device has, as the lock screen's "+" fans them out, then Editor and
/// Reminder; a Note captured there shows on top of the Agenda, as one
/// captured on the Agenda did. What comes later goes under it.
class DashboardScreen extends StatefulWidget {
  final Notes notes;
  final Places places;
  final BrowserTrail trail;
  final AlarmSync alarms;

  /// The user's own Profile, whose picture is the Profile button's icon.
  final OwnProfileModel profile;

  /// Called after the theme was changed in Settings.
  final VoidCallback? onThemeChanged;

  /// The way to the Agenda and the Areas list beside it.
  final HomePager pager;

  const DashboardScreen({
    super.key,
    required this.notes,
    required this.places,
    required this.trail,
    required this.alarms,
    required this.profile,
    required this.pager,
    this.onThemeChanged,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with ReloadsOnLogChange {
  Store get _store => widget.notes.store;

  @override
  Store get log => _store;

  DashboardCounts? _counts;

  /// Whether a read runs, and whether the log changed meanwhile.
  var _reading = false;
  var _again = false;

  /// Whether Ask is switched on (#333), read with the counts.
  late bool _mayAsk = _store.askOn;

  late final AppLifecycleListener _lifecycle;

  bool get _shown => widget.pager.shown.value == HomePager.dashboard;

  @override
  void initState() {
    super.initState();
    widget.pager.shown.addListener(_pageShown);
    // Maybe a new day meanwhile.
    _lifecycle = AppLifecycleListener(onResume: reloadLog);
    // After the first frame, which waits for nothing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reloadLog();
    });
  }

  @override
  void dispose() {
    widget.pager.shown.removeListener(_pageShown);
    _lifecycle.dispose();
    super.dispose();
  }

  /// Back on the Dashboard, the Areas opened meanwhile close, as back on
  /// the Agenda, and the counts are read again.
  void _pageShown() {
    if (!_shown) return;
    LockScope.of(context)?.closeAreas();
    _read();
  }

  /// The log changed while the Dashboard is in sight, or it came back
  /// into sight after a change: read while it is the page shown.
  @override
  void reloadLog() {
    if (_shown) _read();
  }

  /// Reads the counts, one read at a time: a change meanwhile reads once
  /// more after it.
  void _read() {
    if (runOver(_store)) return;
    if (_reading) {
      _again = true;
      return;
    }
    _reading = true;
    final FutureOr<DashboardCounts> reading;
    try {
      reading = _readCounts(widget.alarms.reader, _store);
    } on Object {
      _reading = false;
      rethrow;
    }
    switch (reading) {
      case DashboardCounts():
        _arrived(reading);
      case Future<DashboardCounts>():
        unawaited(
          reading.then(_arrived, onError: (Object _) => _arrived(null)),
        );
    }
  }

  void _arrived(DashboardCounts? counts) {
    _reading = false;
    if (!mounted) return;
    setState(() {
      if (counts != null) _counts = counts;
      _mayAsk = _store.askOn;
    });
    if (_again) {
      _again = false;
      reloadLog();
    }
  }

  /// [open] over the Dashboard; back on it the Areas opened there close
  /// and the counts and Ask are read again.
  Future<void> _over(Future<void> Function() open) async {
    await open();
    if (!mounted) return;
    LockScope.of(context)?.closeAreas();
    _read();
  }

  /// The Area for people, its PIN first when it is locked; the Areas
  /// list while there is none, until People have a page of their own.
  Future<void> _openPeople() async {
    final area = PersonCards(_store).peopleArea();
    if (area == null) {
      widget.pager.showAreas();
      return;
    }
    await _over(() async {
      final open = await openLockedArea(
        context,
        LockScope.of(context),
        area.id,
        areaName(context.t, area),
      );
      if (!open || !mounted) return;
      widget.trail.choseArea(area);
      await Navigator.of(context).push(
        BrowserRoute<void>(
          place: ShownPlace.area(area.id),
          builder: (_) => AreaScreen(
            notes: widget.notes,
            places: widget.places,
            trail: widget.trail,
            areaId: area.id,
          ),
        ),
      );
    });
  }

  /// The Settings on top: their first page, or [page] at [section].
  Future<void> _openSettings({SettingsPage? page, String? section}) => _over(
    () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          store: _store,
          alarms: widget.alarms,
          onThemeChanged: widget.onThemeChanged,
          trail: widget.trail,
          page: page,
          section: section,
        ),
      ),
    ),
  );

  Future<void> _openImports() => _over(
    () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ImportsScreen(store: _store, trail: widget.trail),
      ),
    ),
  );

  Future<void> _openProfile() => _over(
    () => openProfile(
      context,
      _store,
      widget.alarms,
      widget.profile,
      onThemeChanged: widget.onThemeChanged,
      trail: widget.trail,
    ),
  );

  void _readIfMounted() {
    if (mounted) reloadLog();
  }

  /// Captures a Note by [way], as the fan's entry did (UI laws,
  /// "Capture"); a Note made shows on top of the Agenda.
  Future<void> _capture(CaptureWay way) => _over(() async {
    if (way == CaptureWay.editor) {
      final made = await editNew(
        context,
        widget.notes,
        widget.places,
        null,
        onChanged: _readIfMounted,
      );
      if (made != null && mounted) widget.pager.showCaptured(made);
      return;
    }
    // At once, as the Agenda showed it under what Capture asks after.
    await captureNote(
      context,
      widget.notes,
      voice: way == CaptureWay.voice,
      photo: way == CaptureWay.photo,
      gallery: way == CaptureWay.gallery,
      paste: way == CaptureWay.paste,
      file: way == CaptureWay.file,
      onCaptured: widget.pager.showCaptured,
      onChanged: _readIfMounted,
    );
  });

  /// The editor of a new Reminder, at once (obf-1277).
  Future<void> _newReminder() =>
      _over(() async => newReminder(context, widget.notes, widget.places));

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final counts = _counts;
    String? count(int? n, String Function(int) said) =>
        n == null || n == 0 ? null : said(n);
    final buttons = <Widget>[
      DashboardButton(
        key: const ValueKey('dashboard-agenda'),
        icon: const Icon(Icons.calendar_today_outlined),
        label: t.sidebarAgenda,
        count: count(counts?.dueToday, t.dashboardDueToday),
        onPressed: widget.pager.showAgenda,
      ),
      DashboardButton(
        key: const ValueKey('dashboard-areas'),
        icon: const Icon(Icons.folder_outlined),
        label: t.areasTitle,
        count: count(counts?.unsorted, t.dashboardUnsorted),
        onPressed: widget.pager.showAreas,
      ),
      DashboardButton(
        key: const ValueKey('dashboard-people'),
        icon: const Icon(Icons.people_outline),
        label: t.dashboardPeople,
        count: count(counts?.people, t.dashboardPersons),
        onPressed: () => unawaited(_openPeople()),
      ),
      DashboardButton(
        key: const ValueKey('dashboard-finances'),
        icon: const Icon(Icons.account_balance_wallet_outlined),
        label: t.dashboardFinances,
        count: count(counts?.accounts, t.dashboardAccounts),
        // The Categories and payee rules, until Finances have a page of
        // their own.
        onPressed: () => unawaited(
          _openSettings(page: SettingsPage.other, section: 'categories'),
        ),
      ),
      DashboardButton(
        key: const ValueKey('dashboard-grooming'),
        icon: const Icon(Icons.cleaning_services_outlined),
        label: t.groomingTitle,
        onPressed: () => unawaited(
          _over(
            () => openGrooming(
              context,
              widget.notes,
              widget.places,
              widget.trail,
            ),
          ),
        ),
      ),
      // Where a folder can be picked and the Imports run beside the app.
      if (ImportsScreen.offered(context))
        DashboardButton(
          key: const ValueKey('dashboard-imports'),
          icon: const Icon(Icons.download_outlined),
          label: t.dashboardImports,
          onPressed: () => unawaited(_openImports()),
        ),
      DashboardButton(
        key: const ValueKey('dashboard-settings'),
        icon: const Icon(Icons.settings_outlined),
        label: t.settingsTitle,
        onPressed: () => unawaited(_openSettings()),
      ),
      // While Ask is switched on (#333, obf-1192).
      if (_mayAsk)
        DashboardButton(
          key: const ValueKey('ask'),
          icon: const Icon(Icons.question_answer_outlined),
          label: t.phoneAskTitle,
          onPressed: () => unawaited(_over(() => openAsk(context, _store))),
        ),
      DashboardButton(
        key: const ValueKey('profile'),
        icon: OwnProfileAvatar(model: widget.profile, size: 24),
        label: t.profileTitle,
        onPressed: () => unawaited(_openProfile()),
      ),
    ];
    return Scaffold(
      appBar: pageBar(context, title: t.dashboardTitle),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 8, 16, 16),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Text(t.dashboardNavigation, style: sectionHeading(context)),
          ),
          Spotlight(
            id: 'dashboard-buttons',
            child: DashboardButtons(children: buttons),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Text(t.dashboardQuick, style: sectionHeading(context)),
          ),
          Spotlight(
            id: 'dashboard-quick',
            child: DashboardButtons(
              children: [
                for (final way in [...captureWays(context), CaptureWay.editor])
                  if (captureWayLook(t, way) case (final icon, final label))
                    QuickButton(
                      key: ValueKey('dashboard-quick-${way.name}'),
                      icon: icon,
                      label: label,
                      onPressed: () => unawaited(_capture(way)),
                    ),
                QuickButton(
                  key: const ValueKey('dashboard-quick-reminder'),
                  icon: Icons.add_alarm,
                  label: t.reminder,
                  onPressed: () => unawaited(_newReminder()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The Dashboard's buttons in columns of equal width, two on a phone and
/// more as the page grows (obf-1276).
class DashboardButtons extends StatelessWidget {
  final List<Widget> children;

  const DashboardButtons({super.key, required this.children});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      final columns = (constraints.maxWidth / 200).floor().clamp(2, 4);
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

/// A navigation button of the Dashboard (obf-1276): an outlined button
/// with its icon over its words and, where one says what waits, its
/// count under them; a screen reader reads them as one.
class DashboardButton extends StatelessWidget {
  final Widget icon;
  final String label;
  final String? count;
  final VoidCallback onPressed;

  const DashboardButton({
    super.key,
    required this.icon,
    required this.label,
    this.count,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = this.count;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        minimumSize: const Size.fromHeight(88),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          IconTheme.merge(data: const IconThemeData(size: 24), child: icon),
          const SizedBox(height: 8),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
          Text(
            count ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// A button of the Dashboard's Quick section (obf-1277): the outlined
/// kind, its icon before its words (UI laws, "Buttons"), as wide as a
/// navigation button above it.
class QuickButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const QuickButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      alignment: AlignmentDirectional.centerStart,
      minimumSize: const Size.fromHeight(48),
    ),
    icon: Icon(icon),
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}
