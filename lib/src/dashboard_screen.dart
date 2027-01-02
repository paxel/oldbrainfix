import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'agenda_reader.dart';
import 'alarm_sync.dart';
import 'app_lock.dart';
import 'area_look.dart';
import 'areas_screen.dart';
import 'ask_screen.dart';
import 'big_screen.dart';
import 'browser.dart';
import 'browser_add.dart';
import 'capture_fan.dart';
import 'capture_screen.dart';
import 'finances_screen.dart';
import 'frogs_screen.dart';
import 'grooming_screen.dart';
import 'home_pages.dart';
import 'imports_screen.dart';
import 'l10n.dart';
import 'look.dart';
import 'merge_into_screen.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'page_bar.dart';
import 'persons_screen.dart';
import 'pictograms.dart';
import 'place_names.dart';
import 'profile.dart';
import 'profile_screen.dart';
import 'routine_editor_screen.dart'
    show deviceWallClock, newReminder, spawnFromNote;
import 'run_over.dart';
import 'running.dart';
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

  /// The Notes in the lists of each Kind with a button (obf-1299), as
  /// many as its search lists.
  final Map<NoteKind, int> kinds;

  /// The locked Areas holding Notes counted in [kinds], by Kind: what a
  /// Kind's button opens first while one is closed (obf-1299).
  final Map<NoteKind, Set<String>> kindAreas;

  final int seq;

  const DashboardCounts({
    required this.dueToday,
    required this.unsorted,
    required this.people,
    required this.accounts,
    this.kinds = const {},
    this.kindAreas = const {},
    required this.seq,
  });
}

/// The Dashboard's counts of [store], with days as [wallClock] shows
/// them. Every Area counts, a locked one too: a number says nothing of
/// what the Notes hold.
DashboardCounts readDashboardCounts(Store store, WallClock wallClock) {
  final seq = store.currentSeq();
  final today = Routines(store).agenda(wallClock).todayRows;
  final (kinds, kindAreas) = _kindCounts(store);
  return DashboardCounts(
    dueToday: [
      for (final row in today)
        if (row.done == null && row.skipped == null) row,
    ].length,
    unsorted: Notes(store).unsortedCount(),
    people: PersonCards(store).persons().length,
    accounts: AccountNotes(store).accounts().length,
    kinds: kinds,
    kindAreas: kindAreas,
    seq: seq,
  );
}

/// The Kinds with a button on the Dashboard (obf-1299), in its order.
const dashboardKinds = [
  NoteKind.login,
  NoteKind.tally,
  NoteKind.shoppingList,
  NoteKind.checklist,
];

/// How many Notes in the lists are of each of [dashboardKinds], the
/// Notes their Kind filter finds, and the locked Areas they are filed in,
/// read in one pass.
(Map<NoteKind, int>, Map<NoteKind, Set<String>>) _kindCounts(Store store) {
  final kinds = NoteKinds(store);
  final locks = AreaLocks(store);
  final counts = <NoteKind, int>{};
  final areas = <NoteKind, Set<String>>{};
  for (final note in Notes(store).all()) {
    final kind = kinds.ofNote(note);
    if (!dashboardKinds.contains(kind)) continue;
    counts[kind] = (counts[kind] ?? 0) + 1;
    if (locks.lockedAreaOf(note) case final area?) {
      (areas[kind] ??= {}).add(area);
    }
  }
  return (counts, areas);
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

/// The start page (obf-1276): one swipe left of the Agenda. On top the
/// Quick section (obf-1277) has a button for each way to capture this
/// Device has, as the lock screen's "+" fans them out, then Editor and
/// Reminder; a Note captured there shows on top of the Agenda, as one
/// captured on the Agenda did. Under it the Favourites (obf-1278): the
/// starred Areas, Topics and Notes in their groups, the Notes as compact
/// cards, the Topics and Notes of a closed locked Area left out; while
/// any are, one row counts them and unlocks their Areas (obf-1295), which
/// stay open while the user works from the Dashboard. Under them, under
/// "Go to", a button for every place of the app, with a count where one
/// says what waits; below Quick, so capture needs no scroll (obf-1299). The counts are read while it shows, beside
/// the app, and again as the log changes; until they are in, the buttons
/// show none.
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

  /// The Favourites (obf-1278): the starred Areas, Topics and Notes.
  List<Area> _starredAreas = const [];
  List<Topic> _starredTopics = const [];

  /// The Area of each starred Topic, by its id.
  Map<String, Area> _topicAreas = const {};
  List<PlacedNote> _starredNotes = const [];

  /// The starred Topics and Notes left out as their locked Areas are
  /// closed (obf-1295), and those Areas.
  var _lockedFavourites = 0;
  Set<String> _lockedAreas = const {};

  /// The locked Areas opened from the Dashboard (obf-1295), by the row of
  /// the Favourites in locked Areas or a starred Area's row: they stay
  /// open while the user works from the Dashboard, and close when another
  /// page shows or the app goes to the background.
  var _kept = <String>{};

  bool get _shown => widget.pager.shown.value == HomePager.dashboard;

  /// The app's lock, listened to: an Area opened or closed anywhere reads
  /// the Favourites again (obf-1295).
  AppLock? _lock;

  @override
  void initState() {
    super.initState();
    widget.pager.shown.addListener(_pageShown);
    // Maybe a new day meanwhile.
    _lifecycle = AppLifecycleListener(onResume: reloadLog, onHide: _hidden);
    // After the first frame, which waits for nothing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reloadLog();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lock = LockScope.of(context);
    if (lock != _lock) {
      _lock?.removeListener(_lockChanged);
      _lock = lock?..addListener(_lockChanged);
    }
    // A language or an Area opened or closed: the Favourites again.
    _readFavourites();
  }

  /// An Area opened or closed: the Favourites again (obf-1295).
  void _lockChanged() {
    if (mounted) setState(_readFavourites);
  }

  @override
  void dispose() {
    widget.pager.shown.removeListener(_pageShown);
    _lock?.removeListener(_lockChanged);
    _lifecycle.dispose();
    super.dispose();
  }

  /// Another page shown, or the Dashboard again: the Areas opened close,
  /// those the Dashboard kept open too (obf-1295); back on the Dashboard,
  /// as back on the Agenda, the counts are read again.
  void _pageShown() {
    _kept = {};
    LockScope.of(context)?.closeAreas();
    if (!_shown) return;
    setState(_readFavourites);
    _read();
  }

  /// The app went to the background: the Areas the Dashboard kept open
  /// close (obf-1295), but not while the system asks for the fingerprint
  /// or face, which hides the app too.
  void _hidden() {
    final lock = LockScope.of(context);
    if (lock == null || _kept.isEmpty || lock.asking) return;
    final kept = _kept;
    _kept = {};
    lock.closeAreas(where: kept.contains);
    setState(_readFavourites);
  }

  /// Closes the Areas opened over the Dashboard, but those it keeps open
  /// (obf-1295) while they still are.
  void _closeOver() {
    final lock = LockScope.of(context);
    if (lock == null) return;
    _kept = {
      for (final id in _kept)
        if (!lock.isAreaClosed(id)) id,
    };
    lock.closeAreas(where: (id) => !_kept.contains(id));
  }

  /// The log changed while the Dashboard is in sight, or it came back
  /// into sight after a change: read while it is the page shown.
  @override
  void reloadLog() {
    if (!_shown) return;
    setState(_readFavourites);
    _read();
  }

  /// Reads the Favourites (obf-1278), only what is starred, without the
  /// Topics and Notes of the locked Areas closed, which it counts with
  /// their Areas (obf-1295).
  void _readFavourites() {
    final t = context.t;
    final closed = LockScope.of(context)?.closedAreas ?? const <String>{};
    String shown(Area area) => areaName(t, area);
    final (:areas, :topics, :notes) = _store.favourites(
      closed: closed,
      shown: shown,
    );
    var locked = 0;
    final lockedAreas = <String>{};
    if (closed.isNotEmpty) {
      final all = _store.favourites(shown: shown);
      final locks = AreaLocks(_store);
      for (final areaId in [
        for (final topic in all.topics) topic.areaId,
        for (final note in all.notes) locks.lockedAreaOf(note),
      ]) {
        if (areaId == null || !closed.contains(areaId)) continue;
        locked++;
        lockedAreas.add(areaId);
      }
    }
    _lockedFavourites = locked;
    _lockedAreas = lockedAreas;
    _starredAreas = areas;
    _starredTopics = topics;
    _topicAreas = {
      for (final topic in topics)
        topic.areaId: ?widget.places.areaById(topic.areaId),
    };
    _starredNotes = placeNotes(widget.places, notes);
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

  /// [open] over the Dashboard; back on it the Areas opened there close,
  /// but those the Dashboard keeps open (obf-1295), and the counts and
  /// Ask are read again.
  Future<void> _over(Future<void> Function() open) async {
    await open();
    if (!mounted) return;
    _closeOver();
    setState(_readFavourites);
    _read();
  }

  /// [area]'s page, its PIN first when it is locked; a locked Area opened
  /// so stays open back on the Dashboard (obf-1295).
  Future<void> _openArea(Area area) => _over(() async {
    final lock = LockScope.of(context);
    final closed = lock?.isAreaClosed(area.id) ?? false;
    final open = await openLockedArea(
      context,
      lock,
      area.id,
      areaName(context.t, area),
    );
    if (!open || !mounted) return;
    if (closed) _kept.add(area.id);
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

  Future<void> _openTopic(Topic topic) => _over(() async {
    widget.trail.choseTopic(topic);
    await Navigator.of(context).push(
      BrowserRoute<void>(
        place: ShownPlace.topic(topic.id),
        builder: (_) => TopicScreen(
          notes: widget.notes,
          places: widget.places,
          topicId: topic.id,
        ),
      ),
    );
  });

  /// The fingerprint, face or PIN once, then every locked Area that holds
  /// a starred Topic or Note opens, and they show in the Favourites
  /// (obf-1295); refused, nothing opens.
  Future<void> _unlockFavourites() async {
    final lock = LockScope.of(context);
    if (lock == null) return;
    final areas = _lockedAreas;
    final ok = await confirmOwner(
      context,
      lock,
      title: context.t.favouritesUnlock,
    );
    if (!ok || !mounted) return;
    for (final id in areas) {
      lock.openArea(id);
      _kept.add(id);
    }
    setState(_readFavourites);
  }

  /// The People page (obf-1280).
  Future<void> _openPeople() => _over(
    () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PersonsScreen(
          notes: widget.notes,
          places: widget.places,
          trail: widget.trail,
        ),
      ),
    ),
  );

  /// The search over every Note with the Kind filter of [kind] typed in,
  /// in the app's language (obf-1299). While a locked Area holding Notes
  /// it counts is closed, the fingerprint, face or PIN first, once, as
  /// the Favourites' Unlock asks (obf-1295): given, those Areas open and
  /// stay open while the user works from the Dashboard, so the list
  /// shows what the count counts; refused, the open Areas' alone.
  Future<void> _openKind(NoteKind kind) => _over(() async {
    final lock = LockScope.of(context);
    final closed = {
      for (final id in _counts?.kindAreas[kind] ?? const <String>{})
        if (lock?.isAreaClosed(id) ?? false) id,
    };
    if (lock != null && closed.isNotEmpty) {
      final ok = await confirmOwner(
        context,
        lock,
        title: context.t.dashboardKindUnlock,
      );
      if (!mounted) return;
      if (ok) {
        for (final id in closed) {
          lock.openArea(id);
          _kept.add(id);
        }
      }
    }
    await Navigator.of(context).push(
      BrowserRoute<void>(
        place: const ShownPlace(PlaceKind.areas),
        builder: (_) => AreasScreen(
          notes: widget.notes,
          places: widget.places,
          trail: widget.trail,
          query: SearchFilters.typed(kind, context.t.localeName),
        ),
      ),
    );
  });

  /// The Finances page (obf-1283).
  Future<void> _openFinances() => _over(
    () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            FinancesScreen(notes: widget.notes, places: widget.places),
      ),
    ),
  );

  /// The Settings on top, their first page.
  Future<void> _openSettings() => _over(
    () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          store: _store,
          alarms: widget.alarms,
          onThemeChanged: widget.onThemeChanged,
          trail: widget.trail,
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
        icon: const Icon(Icons.today_outlined),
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
        icon: const Icon(Icons.payments_outlined),
        label: t.dashboardFinances,
        count: count(counts?.accounts, t.dashboardAccounts),
        onPressed: () => unawaited(_openFinances()),
      ),
      for (final kind in dashboardKinds)
        if (_kindLook(t, kind) case (final label, final said))
          // The tip on the first stands for all four (obf-1299).
          Spotlight(
            id: 'dashboard-kinds',
            on: kind == dashboardKinds.first,
            child: DashboardButton(
              key: ValueKey('dashboard-kind-${kind.name}'),
              icon: Icon(kindIcon(kind)),
              label: label,
              count: count(counts?.kinds[kind], said),
              onPressed: () => unawaited(_openKind(kind)),
            ),
          ),
      // The Frogs, as the Areas list's frog opens them (obf-1313): after
      // the Kinds' lists, a list of things to do too.
      DashboardButton(
        key: const ValueKey('dashboard-frogs'),
        icon: const FrogIcon(),
        label: t.frogsTitle,
        onPressed: () => unawaited(
          _over(() => openFrogs(context, widget.notes, widget.places)),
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
          icon: const Icon(Icons.file_download_outlined),
          label: t.dashboardImports,
          onPressed: () => unawaited(_openImports()),
        ),
      // What runs in the background, also when nothing runs, so a
      // finished or failed job can be read afterwards (obf-1306).
      DashboardButton(
        key: const ValueKey('dashboard-running'),
        icon: const Icon(Icons.hourglass_top_outlined),
        label: t.jobsTitle,
        onPressed: () => openRunning(context),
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
    ];
    // The buttons 16 in from the edges, the Favourites' rows and cards
    // as wide as on every list.
    const sides = EdgeInsets.symmetric(horizontal: 16);
    return Scaffold(
      appBar: pageBar(
        context,
        // The band-aid brain of the feature graphic, title-high and
        // silent: the title is still read as the app's name (obf-1308).
        title: t.appTitle,
        titleIcon: Image.asset(
          'assets/brain.png',
          key: const ValueKey('brain'),
          height: 28,
          excludeFromSemantics: true,
        ),
        // The Profile with its picture, at the bar's right end, no
        // longer among the buttons (obf-1307).
        actions: [
          IconButton(
            key: const ValueKey('profile'),
            tooltip: t.profileTitle,
            onPressed: () => unawaited(_openProfile()),
            icon: ActionIcon(
              OwnProfileAvatar(model: widget.profile, size: 24),
              t.profileTitle,
            ),
          ),
        ],
      ),
      body: ListView(
        // The bar took the status bar's height: read here, above the
        // Scaffold, it would come again under the bar as an empty row
        // over "Quick" (obf-1309).
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(0, 8, 0, 16),
        ).copyWith(top: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: Text(t.dashboardQuick, style: sectionHeading(context)),
          ),
          Spotlight(
            id: 'dashboard-quick',
            child: Padding(
              padding: sides,
              child: DashboardButtons(
                children: [
                  for (final way in [
                    ...captureWays(context),
                    CaptureWay.editor,
                  ])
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
          ),
          const SizedBox(height: 16),
          ..._favourites(t),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: Text(t.dashboardNavigation, style: sectionHeading(context)),
          ),
          Spotlight(
            id: 'dashboard-buttons',
            child: Padding(
              padding: sides,
              child: DashboardButtons(children: buttons),
            ),
          ),
        ],
      ),
    );
  }

  /// The Favourites under the Quick section (obf-1278), as their page
  /// showed them until then: under the heading "Favourites" the groups
  /// Areas, Topics and Notes, a group with none left out, above them the
  /// row of those in locked Areas closed (obf-1295); with nothing
  /// starred, how to star.
  List<Widget> _favourites(AppLocalizations t) {
    final lock = LockScope.of(context);
    final empty =
        _starredAreas.isEmpty &&
        _starredTopics.isEmpty &&
        _starredNotes.isEmpty &&
        _lockedFavourites == 0;
    return [
      // The place widget's tip (obf-1329) follows the Favourites' on
      // their heading: the widget opens one place as a star lists it.
      Spotlight(
        id: 'dashboard-place-widget',
        child: Spotlight(
          id: 'dashboard-favourites',
          child: Padding(
            key: const ValueKey('dashboard-favourites'),
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: Text(t.favouritesTitle, style: sectionHeading(context)),
          ),
        ),
      ),
      if (empty)
        Padding(
          key: const ValueKey('dashboard-favourites-empty'),
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(t.favouritesEmpty),
        ),
      // Naming no Note and no Topic, only how many (obf-1295).
      if (_lockedFavourites > 0)
        placeRow(
          key: const ValueKey('favourites-locked'),
          title: t.favouritesLocked(_lockedFavourites),
          leading: const Icon(Icons.lock_outline),
          onTap: () => unawaited(_unlockFavourites()),
          trailing: TextButton(
            key: const ValueKey('favourites-unlock'),
            onPressed: () => unawaited(_unlockFavourites()),
            child: ActionWords(Icons.lock_open_outlined, Text(t.unlock)),
          ),
        ),
      if (_starredAreas.isNotEmpty) ...[
        _FavouritesHeading(t.favouritesAreas),
        for (final area in _starredAreas)
          placeRow(
            key: ValueKey('favourite-area-${area.id}'),
            title: areaName(t, area),
            leading: areaMark(area),
            locked: lock?.isAreaClosed(area.id) ?? false,
            onTap: () => unawaited(_openArea(area)),
          ),
      ],
      if (_starredTopics.isNotEmpty) ...[
        _FavouritesHeading(t.favouritesTopics),
        for (final topic in _starredTopics)
          if (_topicAreas[topic.areaId] case final area?)
            placeRow(
              key: ValueKey('favourite-topic-${topic.id}'),
              title: topicName(t, topic),
              // Its Area, as two Areas may hold a Topic of one name.
              subtitle: areaName(t, area),
              leading: topicMark(context, area, topic) ?? areaMark(area),
              onTap: () => unawaited(_openTopic(topic)),
            ),
      ],
      if (_starredNotes.isNotEmpty) ...[
        _FavouritesHeading(t.favouritesNotes),
        // Compact, as nothing else on the Dashboard is long.
        ...diaryCards(
          context,
          _starredNotes,
          (note) => unawaited(
            _over(() => fileNote(context, widget.notes, widget.places, note)),
          ),
          (note) => unawaited(
            _over(() => mergeNote(context, widget.notes, widget.places, note)),
          ),
          (note) => unawaited(
            _over(() => openNote(context, widget.notes, widget.places, note)),
          ),
          notes: widget.notes,
          onChanged: _readIfMounted,
          // From every Area: no title names one.
          showPlace: (_) => true,
          onSchedule: (note, spawn) => unawaited(
            _over(
              () => spawnFromNote(
                context,
                widget.notes,
                widget.places,
                note,
                spawn: spawn,
              ),
            ),
          ),
          compact: true,
        ),
      ],
    ];
  }
}

/// The heading of a group of the Favourites: Areas, Topics or Notes.
class _FavouritesHeading extends StatelessWidget {
  final String text;

  const _FavouritesHeading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// The words of the button of [kind], one of [dashboardKinds], and of
/// its count.
(String, String Function(int)) _kindLook(AppLocalizations t, NoteKind kind) =>
    switch (kind) {
      NoteKind.login => (t.dashboardLogins, t.dashboardLoginCount),
      NoteKind.tally => (t.dashboardTallies, t.dashboardTallyCount),
      NoteKind.shoppingList => (
        t.dashboardShoppingLists,
        t.dashboardShoppingListCount,
      ),
      _ => (t.dashboardChecklists, t.dashboardChecklistCount),
    };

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
      child: Pictograms.of(context)
          ? Center(
              child: Pictogram(
                icon: icon,
                words: Column(
                  children: [
                    Text(label, textAlign: TextAlign.center),
                    if (count != null) Text(count),
                  ],
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                IconTheme.merge(
                  data: const IconThemeData(size: 24),
                  child: icon,
                ),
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
      alignment: Pictograms.of(context)
          ? Alignment.center
          : AlignmentDirectional.centerStart,
      minimumSize: const Size.fromHeight(48),
    ),
    icon: besideWords(context, Icon(icon)),
    label: ActionWords(
      icon,
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}
