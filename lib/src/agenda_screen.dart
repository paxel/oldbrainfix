import 'dates.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, RenderSliverMultiBoxAdaptor;
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';

import 'agenda_focus.dart';
import 'agenda_group.dart';
import 'agenda_rows.dart';
import 'agenda_widget.dart';
import 'agenda_reader.dart';
import 'alarm_platform.dart';
import 'ask_screen.dart' show openAsk;
import 'alarm_sync.dart';
import 'announcements.dart';
import 'app_lock.dart';
import 'appointments.dart';
import 'area_offer_screen.dart';
import 'areas_screen.dart';
import 'big_screen.dart';
import 'browser.dart';
import 'all_routines_screen.dart';
import 'card_glance.dart';
import 'capture_fan.dart';
import 'capture_requests.dart';
import 'capture_screen.dart';
import 'contacts_platform.dart';
import 'frogs_screen.dart';
import 'held_sent_items_screen.dart';
import 'home_pages.dart';
import 'l10n.dart';
import 'look.dart';
import 'merge_into_screen.dart';
import 'missed_summary_card.dart';
import 'month_screen.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'occurrence_answers.dart';
import 'page_bar.dart';
import 'people_cards.dart';
import 'place_names.dart';
import 'nudge_screen.dart';
import 'photo_platform.dart';
import 'routine_editor_screen.dart';
import 'routine_history_screen.dart';
import 'run_over.dart';
import 'schedule_text.dart';
import 'session_view.dart';
import 'setup_screen.dart';
import 'spotlight.dart';
import 'system_bars.dart';
import 'tap_mark.dart';
import 'tally_view.dart';
import 'text_marks_view.dart';
import 'tick_saves.dart';
import 'unit_system.dart';

/// What the menu of an Occurrence's row does.
enum _RowChoice { schedule, history }

/// What the Agenda's "+" makes (obf-1304), in the order it fans out.
enum _AgendaNew { reminder, routine, session }

/// The Agenda (CONTEXT.md), one swipe right of the Dashboard: today's Occurrences, all-day first and
/// then by time, a visible gap, and tomorrow's in dimmer colours, then
/// the five days after the same way, each under its weekday and date.
/// Each is checked off as Done on its own, the coming days' already
/// today. A Note captured from the Dashboard's Quick section (obf-1277)
/// shows its card on top with its enrich options until the browser opens
/// or the app comes back. Its "+" fans out New Reminder, New Routine and,
/// in Advanced, New Session (obf-1304), and captures nothing; the bar
/// opens the list of all Routines and Reminders and the month calendar
/// and makes today quiet. The Areas list is a swipe away and
/// the Dashboard's; the Profile, Settings and Ask are on the Dashboard
/// (obf-1276), and Running too (obf-1306). Each
/// row's ⋮, or a long press on it, answers it, opens its schedule, and a
/// Routine's leads to its history. A red
/// banner on top shows while alarms lack a permission, and leads to the
/// setup. Below it the Missed Summary shows until "seen", and under it
/// the "x Unsorted" banner while Notes are Unsorted, opening them, and
/// the "x Sent Items waiting" line while strangers' Sent Items wait to
/// be shown, accepted or declined, opening their list. At local
/// midnight the Agenda moves on to the new day, and whenever an
/// Occurrence becomes Missed the summary takes it in. Whatever another
/// app shares in opens in Capture over the Agenda, filled in and
/// Unsorted, and so does the capture screen a shortcut, tile, widget or
/// hardware button asked for, just as from "+". An Occurrence from a
/// locked Area set to Masked shows its masked text and can still be
/// checked off; opening it, or its history, asks to open its Area first.
/// Back on the Agenda, every Area opened meanwhile is closed again.
///
/// The Occurrence whose notification was tapped shows marked where the
/// Agenda lists it, today, in the Missed Summary or on a coming day,
/// scrolled into view; listed nowhere, the top says when it was Done or
/// skipped meanwhile (obf-1039).
///
/// Under today's timed Occurrences the "Eat a frog" section offers
/// today's pick of two Frogs (ADR 0027), written for the user's own
/// Devices as it loads; each has "Another one" to swap it. Once one is
/// checked off, only that one shows, struck through, for the day. Its
/// heading opens the Frog view; it shows while a Frog is open or one was
/// eaten today. A Frog of a Masked Area shows masked, as an Occurrence.
///
/// A Session's group today lists its picks under its title (ADR 0029,
/// #208), written for everyone the Session reaches as it loads: each an
/// entry with its box, which with its words opens its entry form, and
/// "Another one" until it has an entry. The title's box only shows Done:
/// once each pick has an entry it checks itself, and a tap on it does
/// nothing. On later days the row says how many it picks. A Masked row
/// lists none, and a pick from a Masked Area shows masked.
///
/// Where switched on, every day also shows the appointments of the
/// calendars picked on the Calendar page (#116), read as the Agenda
/// loads, on resume and on a new day, and never kept: the all-day ones
/// after the all-day Occurrences, the timed ones among the timed
/// Occurrences by time. They are read only, marked with their calendar,
/// and "Copy into a Note" makes a Note of one.
///
/// Today also shows the Shopping Lists with open Lines, after the
/// all-day rows, each as the user chose for it (#186, #208): its name as
/// a heading with each open Line under it with its box, or the heading
/// alone with how many are open, or none. A tap opens the list; a Masked
/// one is the heading alone and names no Line.
///
/// After them today shows each Checklist without a Routine or Reminder
/// that has open Lines and that the user did not switch off for their
/// own Agenda (#143, #208): its name as a heading with its open Lines
/// under it, each with its box; a tap opens it, and a Masked one is the
/// heading alone with its counts, naming nothing of it.
class AgendaScreen extends StatefulWidget {
  /// How much tomorrow and the days after are faded.
  static const tomorrowOpacity = 0.55;

  /// How many days the Agenda shows, today included.
  static const days = AgendaDays.shown;

  final Notes notes;
  final Places places;

  /// The notes browser's last selections, kept between visits.
  final BrowserTrail trail;

  /// The Device's alarms: taps applied and permissions changed.
  final AlarmSync alarms;

  /// The quick entry points asking for a capture screen.
  final CaptureRequests requests;

  /// The way to the Areas list and the Dashboard beside the Agenda
  /// (#258, obf-1276).
  final HomePager pager;

  /// The Occurrence a notification tap asks to show marked (obf-1039).
  final AgendaFocus? focus;

  const AgendaScreen({
    super.key,
    required this.notes,
    required this.places,
    required this.trail,
    required this.alarms,
    required this.pager,
    this.requests = const NoCaptureRequests(),
    this.focus,
  });

  /// How many times an Agenda read its rows, for the tests that count
  /// them: once per change (#205).
  @visibleForTesting
  static var loads = 0;

  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> with TicksAtOnce {
  late final _routines = Routines(widget.notes.store);
  late final _alarms = Alarms(widget.notes.store);
  late final _locks = AreaLocks(widget.notes.store);
  late final _frogs = Frogs(widget.notes.store);
  late final _sessions = Sessions(widget.notes.store);

  late final _checklists = Checklists(widget.notes.store);
  late final _shopping = ShoppingLists(widget.notes.store);

  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  MissedSummary _missed = const MissedSummary(routines: [], nextChange: null);

  /// The days as read last, for a calendar read to go into (#205).
  AgendaDays? _days;
  List<DayEntry> _today = const [];
  List<DayEntry> _tomorrow = const [];

  /// The days after tomorrow, each with its rows.
  List<({Day day, List<DayEntry> rows})> _later = const [];

  /// The appointments of the calendars picked to show here, as read
  /// last, with those calendars by id; none while that is off (#116).
  List<Appointment> _appointments = const [];
  Map<String, ReadCalendar> _readCalendars = const {};

  /// Counts the calendar reads, so only the latest one's answer shows.
  var _calendarReads = 0;

  /// The appointment rows a tap unfolded, by [AppointmentPiece.key].
  final _unfoldedAppointments = <String>{};

  /// The days a tap on their heading folded (true) or unfolded (false)
  /// (obf-1305), kept until the app is closed; any other day follows
  /// [_foldedAtFirst].
  final _folds = <Day, bool>{};
  var _unsorted = 0;

  /// The units the targets of a Session's picks show in.
  var _system = UnitSystem.metric;

  /// Today's "Eat a frog" section, and its Frogs as they show.
  FrogsToday? _frogsToday;
  List<ShownFrog> _frogRows = const [];

  /// How many strangers' Sent Items wait (#91).
  var _waiting = 0;
  var _offers = 0;

  /// When today's quiet day ends, read with the rows; null while today
  /// is not quiet (obf-1044).
  DateTime? _quietUntil;

  /// The Note captured last from here, shown on top until it is let go.
  String? _capturedId;
  PlacedNote? _captured;

  /// The captured Note when a tap switched its card to the compact view;
  /// it starts detailed, its buttons at hand for what was not done while
  /// capturing (#189).
  String? _compactId;

  /// Where shares come from; set with the first dependencies.
  PhotoPlatform? _photos;
  StreamSubscription<void>? _shares;
  late final StreamSubscription<void> _requests;

  /// Set while a share or a requested capture is open, so two never
  /// stack.
  var _opening = false;

  /// The Occurrence a notification tap asked for (obf-1039), until its
  /// rows are read; then the one marked and where, until the app goes
  /// out of sight or another tap asks for another.
  AgendaFocusAsk? _seeking;
  ({OpenedOccurrence occurrence, AgendaFound where})? _marked;

  /// Finds the marked row, to scroll it into view.
  final _markKey = GlobalKey();

  /// Finds the Today heading, kept in view over a marked row right under
  /// it (obf-1137).
  final _todayKey = GlobalKey();

  /// Inside the list of the rows, to scroll it while the marked row is
  /// not built yet.
  BuildContext? _listContext;

  @override
  void initState() {
    super.initState();
    _load();
    unawaited(_readCalendar());
    _lifecycle = AppLifecycleListener(
      // Back from the background, the last capture is old news. A
      // dialog or the notification shade only makes the app inactive.
      onShow: () => _capturedId = null,
      // Out of sight, a row a notification tap marked is old news too.
      onHide: () {
        if (_marked != null && mounted) setState(() => _marked = null);
      },
      // Maybe a new day, maybe something shared or a capture asked
      // for meanwhile.
      onResume: () {
        // A run a Restart ended reads its closed store no more (obf-1059).
        if (runOver(widget.notes.store)) return;
        _reload();
        unawaited(_readCalendar());
        unawaited(_openWaiting());
      },
    );
    widget.alarms.addListener(_alarmsChanged);
    // Notes sorted on a page opened from elsewhere, like the Nudge
    // screen, change the Unsorted count.
    widget.notes.store.addListener(_logChanged);
    _requests = widget.requests.arrived.listen((_) => _openWaiting());
    widget.pager.shown.addListener(_pageShown);
    widget.pager.captured.addListener(_capturedOnDashboard);
    widget.focus?.addListener(_focusAsked);
    // Asked before the Agenda came up, as on a start by the tap.
    _seeking = widget.focus?.take();
    _seek();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_photos != null) return;
    final photos = _photos = PhotoScope.of(context);
    _shares = photos.sharedArrived.listen((_) => _openWaiting());
    // Shared or asked for before the Agenda was up, as on a start by a
    // share or a shortcut.
    WidgetsBinding.instance.addPostFrameCallback((_) => _openWaiting());
  }

  @override
  void dispose() {
    unawaited(_shares?.cancel());
    unawaited(_requests.cancel());
    _timer?.cancel();
    widget.alarms.removeListener(_alarmsChanged);
    widget.notes.store.removeListener(_logChanged);
    widget.pager.shown.removeListener(_pageShown);
    widget.pager.captured.removeListener(_capturedOnDashboard);
    widget.focus?.removeListener(_focusAsked);
    _lifecycle.dispose();
    super.dispose();
  }

  /// The Areas list came to rest in view, the Dashboard, or the Agenda
  /// again. Back on the Agenda once the swipe is over, never during it,
  /// the Areas opened meanwhile close and it reads its rows again; from
  /// the Dashboard, whose Settings choose the calendars, its
  /// appointments too (obf-1276).
  void _pageShown() {
    final shown = widget.pager.shown.value;
    final from = _lastPage;
    _lastPage = shown;
    if (shown != HomePager.agenda) {
      _capturedId = null;
      return;
    }
    _closeAreas();
    _reload();
    if (from == HomePager.dashboard) unawaited(_readCalendar());
  }

  /// A Note captured on the Dashboard (obf-1277) shows on top, as one
  /// captured here does.
  void _capturedOnDashboard() {
    final id = widget.pager.captured.value;
    if (id == null) return;
    widget.pager.captured.value = null;
    _capturedId = id;
    _reloadIfMounted();
  }

  /// The page shown before, for [_pageShown].
  late int _lastPage = widget.pager.shown.value;

  /// Reloads just after the next local midnight, or when the next
  /// Occurrence becomes Missed if that comes first, while the Agenda is
  /// open.
  void _armTimer() {
    _timer?.cancel();
    final now = widget.notes.store.clock();
    final wall = deviceWallClock(now.toUtc());
    final midnight = DateTime(wall.year, wall.month, wall.day + 1);
    var wait = midnight.difference(now);
    final missed = _missed.nextChange?.difference(now);
    if (missed != null && missed < wait) wait = missed;
    wait += const Duration(seconds: 1);
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (runOver(widget.notes.store)) return;
      _reload();
      unawaited(_readCalendar());
    });
  }

  /// Reads the appointments of the calendars picked to show here, over
  /// the Agenda's days and a day either side, off the UI thread on the
  /// platform's side; shows them once they arrive. Nothing is kept.
  Future<void> _readCalendar() async {
    final store = widget.notes.store;
    final source = AppointmentScope.of(context);
    final read = ++_calendarReads;
    final picked = store.agendaCalendarOn
        ? store.agendaCalendars
        : const <String>{};
    var appointments = const <Appointment>[];
    var calendars = const <ReadCalendar>[];
    if (source.available && picked.isNotEmpty && await source.granted()) {
      final today = Day.today(store.clock(), deviceWallClock);
      final from = DateTime(today.year, today.month, today.day - 1);
      final until = DateTime(
        today.year,
        today.month,
        today.day + AgendaScreen.days + 1,
      );
      calendars = await source.calendars();
      appointments =
          await source.appointments(from.toUtc(), until.toUtc(), picked) ??
          const [];
    }
    if (!mounted || read != _calendarReads) return;
    final shown = [
      for (final appointment in appointments)
        if (picked.contains(appointment.calendarId)) appointment,
    ];
    // Nothing shown before nor now, as while the calendar is off.
    if (shown.isEmpty &&
        _appointments.isEmpty &&
        calendars.isEmpty &&
        _readCalendars.isEmpty) {
      return;
    }
    // Into the days as read, without reading the log again (#205).
    setState(() {
      _appointments = shown;
      _readCalendars = {
        for (final calendar in calendars) calendar.id: calendar,
      };
      if (_days case final days?) _show(days.withAppointments(shown));
    });
  }

  /// Set while [_load] writes today's picks, or the app's store hears
  /// of those an isolate wrote, so the log's change by its own picks
  /// reads nothing again (#205).
  var _loading = false;

  /// Set while a read runs off the UI thread (#207); [_again] when a
  /// change asked for one more meanwhile.
  var _reading = false;
  var _again = false;

  /// How often the log changed while the read off the UI thread ran.
  var _heard = 0;

  /// What the boxes tapped here show until the next read is in, by
  /// [_boxKey]: checked or not (#207). A tap shows at once, and a second
  /// one undoes what the first did.
  final _tapped = <String, bool>{};

  /// The picks "Another one" swapped in until the next read is in, by
  /// [_swapKey] of the pick the last read had there (obf-1367).
  final _swapped = <String, SessionPick>{};

  /// The key of the box of a Routine's [occurrence], of one of its Lines
  /// with [line], a Frog's with [frog], or a list's Line with [line]
  /// alone.
  static String _boxKey({
    String? routine,
    Occurrence? occurrence,
    String? line,
    String? frog,
  }) =>
      tickKey(routine: routine, occurrence: occurrence, line: line, frog: frog);

  /// What the box [key] shows as tapped: while its save waits (#338),
  /// then until the rows are read again (#207); null when untapped.
  bool? _tap(String key) =>
      TickSaves.instance.waiting<bool>(key) ?? _tapped[key];

  /// Reads the rows with the alarms' reader: at once on the store, or
  /// off the UI thread, the last rows showing meanwhile (#207).
  void _load() {
    AgendaScreen.loads++;
    final store = widget.notes.store;
    final FutureOr<AgendaLoad> loading;
    // Writes today's picks when they are new, before the rows read their
    // Done; the log's change they make is no reason to read again.
    _loading = true;
    try {
      loading = widget.alarms.reader.load(
        store,
        deviceWallClock,
        deviceUnitSystem(store),
      );
    } finally {
      _loading = false;
    }
    switch (loading) {
      case AgendaLoad():
        _apply(loading);
      case Future<AgendaLoad>():
        unawaited(_loaded(loading));
    }
  }

  /// Shows the read [loading] once it arrives, unless the log changed
  /// since it was read: then it reads again (#207).
  Future<void> _loaded(Future<AgendaLoad> loading) async {
    _reading = true;
    _heard = 0;
    try {
      // The picks it wrote on a connection of its own, the store heard
      // of on the way (#207), even with the Agenda closed meanwhile.
      final load = await loading;
      if (!mounted) return;
      final store = widget.notes.store;
      if (_heard > (load.wrote ? 1 : 0)) _again = true;
      if (load.seq == store.currentSeq()) {
        setState(() => _apply(load));
      } else {
        _again = true;
      }
    } finally {
      _reading = false;
      if (_again && mounted) {
        _again = false;
        _reload();
      }
    }
  }

  /// Shows what [load] read.
  void _apply(AgendaLoad load) {
    _tapped.clear();
    _swapped.clear();
    final frogs = _frogsToday = load.frogs;
    _show(
      _appointments.isEmpty
          ? load.days
          : load.days.withAppointments(_appointments),
    );
    _missed = load.missed;
    _unsorted = load.unsorted;
    // The widget's snapshot is made of this read, not of one of its own
    // (#204); it reads the calendar itself.
    widget.alarms.agendaRead(
      AgendaRead(
        wallClock: deviceWallClock,
        days: load.days,
        frogs: frogs,
        missed: _missed,
        unsorted: _unsorted,
      ),
      seq: load.seq,
    );
    // Counted from the pending sets, without reading each held file.
    _waiting = widget.notes.store.pendingSets
        .where((s) => s.kind == sentItemPendingKind)
        .length;
    _offers = widget.notes.store.pendingSets
        .where((s) => s.kind == areaOfferPendingKind)
        .length;
    // Read again after every change, a synced one too, and just after
    // midnight, when the quiet day is over (obf-1044).
    _quietUntil = widget.notes.store.quietUntil(deviceWallClock);
    _armTimer();
    final captured = _capturedId == null
        ? null
        : widget.notes.byId(_capturedId ?? '');
    _captured =
        captured == null ||
            captured.isTrashed ||
            captured.isMerged ||
            (LockScope.of(context)?.hides(captured) ?? false)
        ? null
        : placeNote(widget.places, captured);
    // A notification tap that waited for the rows.
    _seek();
  }

  /// Whether this Device hides what is checked on the Agenda (#217), as
  /// the rows were read.
  bool get _hidesChecked => _days?.hidesChecked ?? false;

  /// A notification tap asked for an Occurrence (obf-1039).
  void _focusAsked() {
    final asked = widget.focus?.take();
    if (asked == null || !mounted) return;
    setState(() {
      _seeking = asked;
      _seek();
    });
  }

  /// Marks the Occurrence asked for where the rows as read list it, once
  /// they are read; after the frame scrolls it into view, or says at the
  /// top that it was Done or skipped meanwhile, and tells where.
  void _seek() {
    final asked = _seeking;
    if (asked == null || _days == null) return;
    _seeking = null;
    final (:occurrence, :found) = asked;
    final where = agendaFound(
      occurrence,
      today: _today,
      missed: _missed,
      tomorrow: _tomorrow,
      later: [for (final day in _later) day.rows],
      routine: _routines.byId(occurrence.routineId),
    );
    final listed = switch (where) {
      AgendaFound.today || AgendaFound.missed || AgendaFound.comingDay => true,
      _ => false,
    };
    _marked = listed ? (occurrence: occurrence, where: where) : null;
    // The day that lists it unfolds, or its row is not there to show
    // (obf-1305).
    if (where == AgendaFound.today || where == AgendaFound.comingDay) {
      if (_dayListing(occurrence) case final day?) _folds[day] = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final t = context.t;
      final line = switch (where) {
        AgendaFound.done => t.notificationAlreadyDone,
        AgendaFound.skipped => t.notificationSkipped,
        _ => null,
      };
      if (line != null) AnnouncementsScope.of(context)?.announce(line);
      if (listed) _reveal();
      found(where);
    });
  }

  /// The day whose rows list [occurrence], as read last.
  Day? _dayListing(OpenedOccurrence occurrence) {
    final days = _days;
    if (days == null) return null;
    bool lists(List<DayEntry> rows) => rows.any((entry) {
      final row = entry.row?.row;
      return row != null &&
          row.routine.id == occurrence.routineId &&
          row.occurrence.key == occurrence.occurrenceKey;
    });
    if (lists(_today)) return days.today;
    if (lists(_tomorrow)) return days.tomorrow;
    for (final (:day, :rows) in _later) {
      if (lists(rows)) return day;
    }
    return null;
  }

  /// Whether [day] starts folded (obf-1305): every day after tomorrow.
  bool _foldedAtFirst(Day day) => switch (_days) {
    final days? => day > days.tomorrow,
    null => false,
  };

  /// Whether [day] shows folded, its heading alone with its count.
  bool _folded(Day day) => _folds[day] ?? _foldedAtFirst(day);

  /// Folds [day], or unfolds it while folded (obf-1305).
  void _toggleFold(Day day) => setState(() => _folds[day] = !_folded(day));

  /// Whether [row] is the one marked among the days' rows.
  bool _marks(AgendaRow row) => switch (_marked) {
    (:final occurrence, :final where) when where != AgendaFound.missed =>
      row.routine.id == occurrence.routineId &&
          row.occurrence.key == occurrence.occurrenceKey,
    _ => false,
  };

  /// Scrolls the marked row into view, a fifth down from the top or less,
  /// so that the heading or row above it starts whole under the bar
  /// ([_whole]). Not built yet, the list goes back to its top and on a
  /// screen at a time until it is, a frame each.
  void _reveal([int tries = 0]) {
    if (!mounted || _marked == null) return;
    final target = _markKey.currentContext?.findRenderObject();
    final list = _listContext;
    final position = list != null && list.mounted
        ? Scrollable.maybeOf(list)?.position
        : null;
    if (position == null) return;
    if (target != null) {
      if (RenderAbstractViewport.maybeOf(target) case final viewport?) {
        position.jumpTo(
          _whole(
            viewport,
            target,
            position,
          ).clamp(position.minScrollExtent, position.maxScrollExtent),
        );
      }
      return;
    }
    if (tries > 0 && position.pixels >= position.maxScrollExtent) return;
    if (tries > 50) return;
    position.jumpTo(
      tries == 0
          ? position.minScrollExtent
          : (position.pixels + position.viewportDimension).clamp(
              position.minScrollExtent,
              position.maxScrollExtent,
            ),
    );
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => _reveal(tries + 1))
      // Also where the list did not move, so the next look comes.
      ..ensureVisualUpdate();
  }

  /// Where the list stops to show [target] (obf-1137): a fifth down from
  /// the top, moved up to where the last of the list's blocks above that
  /// starts (a heading, a row, a banner), so none is cut by the bar; the
  /// list's own top for its first block. A first row of today keeps the
  /// Today heading over it. Where that leaves [target] cut at the bottom,
  /// at [target]'s own top.
  double _whole(
    RenderAbstractViewport viewport,
    RenderObject target,
    ScrollPosition position,
  ) {
    final wanted = viewport.getOffsetToReveal(target, 0.2).offset;
    final own = viewport.getOffsetToReveal(target, 0).offset;
    var node = target.parent;
    while (node != null && node is! RenderSliverMultiBoxAdaptor) {
      node = node.parent;
    }
    if (node is! RenderSliverMultiBoxAdaptor) return wanted;
    double? start;
    double? first;
    for (var child = node.firstChild; child != null;) {
      final top = viewport.getOffsetToReveal(child, 0).offset;
      if (node.indexOf(child) == 0) first = top;
      if (top <= wanted && (start == null || top > start)) start = top;
      child = node.childAfter(child);
    }
    if (start == null) {
      // Nothing above is built: near the top, the list's top.
      return wanted <= position.minScrollExtent
          ? position.minScrollExtent
          : own;
    }
    if (_todayKey.currentContext?.findRenderObject()
        case RenderBox(:final size) && final today) {
      final heading = viewport.getOffsetToReveal(today, 0).offset;
      if ((heading + size.height - start).abs() < 1) start = heading;
    }
    if (first != null && start <= first) start = position.minScrollExtent;
    final lowest = viewport.getOffsetToReveal(target, 1).offset;
    return start < lowest ? own : start;
  }

  /// Shows the rows of [days].
  void _show(AgendaDays days) {
    _days = days;
    _system = days.system;
    _today = days.todayRows;
    _tomorrow = days.tomorrowRows;
    _later = days.later;
    _frogRows = days.frogs;
  }

  /// Back on the Agenda: the Areas opened meanwhile close again.
  void _closeAreas() => LockScope.of(context)?.closeAreas();

  /// Opens the locked Area [row] comes from first, when it is closed;
  /// whether the way is open.
  Future<bool> _openAreaOf(AgendaRow row) => _openAreaOfNote(row.note);

  /// Opens the locked Area [note] is filed in first, when it is closed;
  /// whether the way is open.
  Future<bool> _openAreaOfNote(Note? note) async {
    final areaId = note == null ? null : _locks.lockedAreaOf(note);
    if (areaId == null) return true;
    final area = widget.places.areaById(areaId);
    return openLockedArea(
      context,
      LockScope.of(context),
      areaId,
      area == null ? '' : areaName(context.t, area),
    );
  }

  var _reloadQueued = false;

  /// Reads the rows again once, however many changes asked for it
  /// meanwhile, and never in the middle of whatever changed (#205): a
  /// check-off and the log's change it makes, a sync's writes, a resume
  /// and its calendar read.
  void _reload() {
    if (_reloadQueued) return;
    _reloadQueued = true;
    scheduleMicrotask(() {
      _reloadQueued = false;
      if (!mounted) return;
      // Once the read running off the UI thread is in (#207).
      if (_reading) {
        // What was tapped meanwhile shows at once.
        setState(() => _again = true);
      } else {
        setState(_load);
      }
    });
  }

  void _reloadIfMounted() {
    if (mounted) _reload();
  }

  /// The log changed: read again, unless the change is the Agenda's own
  /// picks written as it read. While a read runs off the UI thread, the
  /// change shows what was tapped and is counted ([_heard]): the picks
  /// that read wrote there, which the store hears of before the read
  /// arrives (#207), are no reason to read again; any other change is.
  void _logChanged() {
    if (_loading) return;
    if (_reading) {
      setState(() => _heard++);
      return;
    }
    _reload();
  }

  /// The alarms' permissions or ringing changed, which only the banner
  /// shows; what a tap applied changed the log, which reads again.
  void _alarmsChanged() {
    if (mounted) setState(() {});
  }

  /// Closes the fan of the lock screen's "+" or the Agenda's when it is
  /// open, before a share or a quick entry point opens Capture over it.
  void _closeFan() =>
      Navigator.of(context).popUntil((route) => route is! FanRoute);

  /// Opens Capture for each share waiting, one after the other, then
  /// the capture screen an entry point asked for, the same as the
  /// Dashboard's Voice or Photo. A shared Note starts Unsorted.
  Future<void> _openWaiting() async {
    final photos = _photos;
    if (photos == null || _opening) return;
    _opening = true;
    try {
      while (mounted) {
        final shared = await photos.takeShared();
        if (!mounted) return;
        if (shared != null) {
          _closeFan();
          // A contact shared from the contacts app becomes a Person
          // (obf-1242), not a Note with an Attachment.
          if (shared.holdsNoNote &&
              shared.files.isNotEmpty &&
              shared.files.every(isVcardFile)) {
            await importVcards(
              Navigator.of(context, rootNavigator: true),
              AnnouncementsScope.of(context),
              context.t,
              widget.notes.store,
              widget.trail,
              shared.files,
            );
            continue;
          }
          await captureNote(
            context,
            widget.notes,
            shared: shared,
            onCaptured: (id) => _capturedId = id,
            onChanged: _reloadIfMounted,
          );
          continue;
        }
        final mode = await widget.requests.take();
        if (mode == null || !mounted) return;
        _closeFan();
        if (mode == CaptureMode.ask) {
          await openAsk(context, widget.notes.store);
          continue;
        }
        await captureNote(
          context,
          widget.notes,
          voice: mode == CaptureMode.voice,
          photo: mode == CaptureMode.photo,
          onCaptured: (id) => _capturedId = id,
          onChanged: _reloadIfMounted,
        );
      }
    } finally {
      _opening = false;
    }
  }

  void _searchTag(BuildContext _, String query) =>
      unawaited(Navigator.of(context).push(_areasRoute(query)));

  /// An Areas list's page of its own, searching for [query], a tag
  /// tapped (ADR 0032); coming back closes the Areas opened on the way.
  BrowserRoute<void> _areasRoute(String query) {
    _capturedId = null;
    final route = BrowserRoute<void>(
      place: const ShownPlace(PlaceKind.areas),
      builder: (_) => AreasScreen(
        notes: widget.notes,
        places: widget.places,
        trail: widget.trail,
        query: query,
      ),
    );
    // Fire and forget: popped never fails, and a failure in what runs
    // after it reaches the crash guard like any other callback's.
    unawaited(
      route.popped.then((_) {
        if (!mounted) return;
        _closeAreas();
        _reload();
      }),
    );
    return route;
  }

  Future<void> _openUnsorted() async {
    await openUnsorted(context, widget.notes, widget.places);
    if (!mounted) return;
    _reload();
  }

  Future<void> _openHeld() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HeldSentItemsScreen(store: widget.notes.store),
      ),
    );
    if (!mounted) return;
    _reload();
  }

  Future<void> _openOffers() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HeldAreaOffersScreen(store: widget.notes.store),
      ),
    );
    if (!mounted) return;
    _reload();
  }

  Future<void> _setUp() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => SetupScreen(
          alarms: widget.alarms,
          onDone: () => Navigator.of(context).pop(),
        ),
      ),
    );
    if (!mounted) return;
    _reload();
  }

  /// "Quiet today" (obf-1044): nothing notifies until midnight; the line
  /// on top shows it at once, so nothing is announced. The log's change
  /// reads the rows again, which stay as they are.
  void _quietToday() {
    final store = widget.notes.store..quietToday(deviceWallClock);
    setState(() => _quietUntil = store.quietUntil(deviceWallClock));
  }

  /// End on the quiet day's line: what is still to come rings again.
  void _endQuietDay() {
    final store = widget.notes.store..endQuietDay(deviceWallClock);
    setState(() => _quietUntil = store.quietUntil(deviceWallClock));
  }

  Future<void> _openAllRoutines() async {
    await openAllRoutines(context, widget.notes, widget.places);
    if (!mounted) return;
    _routineEdited();
  }

  /// Fans out of "+" laid out under [button] what it makes (obf-1304),
  /// New Session only in Advanced (#197), and opens the editor of the one
  /// picked.
  Future<void> _plus(BuildContext button) async {
    final anchor = fanAnchor(context, button);
    if (anchor == null) return;
    final picked = await Navigator.of(context).push(
      FanRoute<_AgendaNew>(
        anchor: anchor,
        values: [
          _AgendaNew.reminder,
          _AgendaNew.routine,
          if (widget.notes.store.advanced) _AgendaNew.session,
        ],
        describe: _describeNew,
        closeKey: const ValueKey('agendaFanClose'),
        barrierLabel: MaterialLocalizations.of(context)
            .modalBarrierDismissLabel,
      ),
    );
    if (!mounted) return;
    switch (picked) {
      case _AgendaNew.reminder:
        await _newReminder();
      case _AgendaNew.routine:
        await _newRoutine();
      case _AgendaNew.session:
        await _newSession();
      case null:
    }
  }

  static FanEntry _describeNew(BuildContext context, _AgendaNew made) {
    final t = context.t;
    final (key, icon, label) = switch (made) {
      _AgendaNew.reminder => (
        'agenda-new-reminder',
        Icons.add_alarm,
        t.newReminder,
      ),
      _AgendaNew.routine => ('agenda-new-routine', Icons.repeat, t.newRoutine),
      _AgendaNew.session => (
        'agenda-new-session',
        Icons.event_repeat,
        t.newSession,
      ),
    };
    return (key: ValueKey(key), icon: Icon(icon), label: label);
  }

  /// What "+" makes (obf-1304): the editor of a new Reminder, Routine or
  /// Session, and back from it the alarms armed again, as back from All
  /// Routines.
  Future<void> _newReminder() async {
    await newReminder(context, widget.notes, widget.places);
    if (!mounted) return;
    _routineEdited();
  }

  Future<void> _newRoutine() async {
    await newRoutine(context, widget.notes, widget.places);
    if (!mounted) return;
    _routineEdited();
  }

  Future<void> _newSession() async {
    await newSession(context, widget.notes, widget.places);
    if (!mounted) return;
    _routineEdited();
  }

  Future<void> _openMonth() async {
    await openMonth(context, widget.notes, widget.places);
    if (!mounted) return;
    // What "+" made there rings too.
    _routineEdited();
    unawaited(_readCalendar());
  }

  /// Back from a Routine's editor: the alarms are armed again.
  void _routineEdited() {
    unawaited(widget.alarms.refresh());
    _reload();
  }

  /// Checks or unchecks the Line [lineId] of [row]'s Checklist for its
  /// Occurrence only; the last Line checked makes it Done.
  void _checkLine(AgendaRow row, String lineId, bool checked) {
    final on = (routineId: row.routine.id, occurrence: row.occurrence);
    _tick(lineTickKey(lineId, on), checked, () {
      checked
          ? _checklists.check(lineId, on: on)
          : _checklists.uncheck(lineId, on: on);
    });
  }

  /// Shows [key] ticked to [to] at once and runs [save] after the frame
  /// (#338); the rows are read again after it, and show the tap until
  /// then. A save that fails shows the box as stored again.
  void _tick(String key, bool to, VoidCallback save) {
    _tapped[key] = to;
    tickAtOnce(key, to, () {
      save();
      _reload();
    }, failed: () => _tapped.remove(key));
  }

  /// Checks the Line [lineId] of a Checklist without a Routine from its
  /// group today, or unchecks it: checked, it stays struck for the day
  /// (#276), unless this Device hides what is checked.
  void _checkListLine(String lineId, bool checked) {
    _tick(_boxKey(line: lineId), checked, () {
      checked ? _checklists.check(lineId) : _checklists.uncheck(lineId);
    });
  }

  /// Checks the Line [lineId] of a Shopping List from its group today,
  /// or brings it back: checked, it stays struck for the day (#276),
  /// unless this Device hides what is checked, and comes back when its
  /// reappear time says.
  void _checkShopping(String lineId, bool checked) {
    _tick(_boxKey(line: lineId), checked, () {
      checked
          ? _shopping.check(lineId, deviceWallClock)
          : _shopping.uncheck(lineId, deviceWallClock);
    });
  }

  /// Opens the Shopping List or Checklist of [note] in its editor, its
  /// locked Area first; with [newLine] the cursor in a new Line after
  /// the open ones (#276).
  Future<void> _openList(Note note, {bool newLine = false}) async {
    if (!await _openAreaOfNote(note) || !mounted) return;
    await openNote(
      context,
      widget.notes,
      widget.places,
      note,
      typeLines: newLine,
    );
    if (!mounted) return;
    _closeAreas();
    _reload();
  }

  void _toggle(AgendaRow row) {
    final key = _boxKey(routine: row.routine.id, occurrence: row.occurrence);
    final done = _tap(key) ?? row.done != null;
    _tick(key, !done, () {
      if (!done) {
        // Its Note may go to the trash with it (#211).
        _routines.checkOff(row.routine.id, row.occurrence);
      } else {
        _routines.unmarkDone(row.routine.id, row.occurrence);
      }
    });
  }

  /// Checks off a Missed Occurrence: Done, late.
  void _checkMissed(Routine routine, Occurrence occurrence) {
    _tick(_boxKey(routine: routine.id, occurrence: occurrence), true, () {
      _routines.checkOff(routine.id, occurrence);
    });
  }

  void _seen() {
    _alarms.markSeen();
    _reload();
  }

  /// A tap on an Occurrence opens the editor of its Note, with Done,
  /// Snooze and Not today at its top once it is due (#270); its locked
  /// Area first. One whose Note is gone or in the trash opens its Routine
  /// instead, the only place left to see it.
  Future<void> _openRow(AgendaRow row) async {
    if (!await _openAreaOf(row) || !mounted) return;
    final note = row.note;
    if (note == null || note.isTrashed) {
      await openRoutine(context, widget.notes, widget.places, row.routine);
    } else {
      await openNote(context, widget.notes, widget.places, note);
    }
    if (!mounted) return;
    _closeAreas();
    _routineEdited();
  }

  /// The ⋮ of an Occurrence's row, or a long press on it, opens a menu
  /// where the finger is: Snooze and Not today while it can be answered
  /// (#269), Edit schedule, which opens its Routine (#270), and a
  /// Routine's history; a calendar file is shared from the Routine's
  /// editor (obf-1014). Edit schedule and History open a locked Area
  /// first, as a Masked row tells
  /// nothing until then; Snooze and Not today answer it as its box does.
  void Function(Offset at) _rowMenu(AgendaRow row) {
    final history = !row.routine.isReminder;
    return (at) => _showRowMenu(row, at, history: history);
  }

  Future<void> _showRowMenu(
    AgendaRow row,
    Offset at, {
    required bool history,
  }) async {
    final t = context.t;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    // As the log has it now, not as the Agenda read it.
    final routine = _routines.byId(row.routine.id) ?? row.routine;
    final checked = _tap(
      _boxKey(routine: row.routine.id, occurrence: row.occurrence),
    );
    final (:snooze, :notToday, :tomorrow) = checked == true
        ? (snooze: false, notToday: false, tomorrow: false)
        : occurrenceAnswers(_routines.store, routine, row.occurrence);
    PopupMenuItem<Object> item(_RowChoice value, IconData icon, String label) =>
        PopupMenuItem(
          key: ValueKey('row-${value.name}'),
          value: value,
          child: Row(
            children: [
              Icon(icon),
              const SizedBox(width: 12),
              Flexible(child: Text(label)),
            ],
          ),
        );
    final answers = occurrenceAnswerItems<Object>(
      t,
      (answer) => answer,
      level: widget.notes.store.snoozeLevel,
      snooze: snooze,
      notToday: notToday,
      tomorrow: tomorrow,
    );
    final items = [
      ...answers,
      if (answers.isNotEmpty) const PopupMenuDivider(),
      item(_RowChoice.schedule, Icons.edit_calendar_outlined, t.editSchedule),
      if (history) item(_RowChoice.history, Icons.history, t.historyTitle),
    ];
    if (items.isEmpty) return;
    final choice = await showMenu<Object>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: items,
    );
    if (!mounted || choice == null) return;
    if (choice is OccurrenceAnswer) {
      answerOccurrence(
        context,
        _routines,
        widget.alarms,
        row.routine.id,
        row.occurrence,
        choice,
      );
      _reload();
      return;
    }
    if (!await _openAreaOf(row) || !mounted) return;
    switch (choice) {
      case _RowChoice.schedule:
        await openRoutine(context, widget.notes, widget.places, row.routine);
        if (!mounted) return;
        _closeAreas();
        _routineEdited();
        return;
      case _RowChoice.history:
        await openHistory(context, widget.notes, row.routine);
    }
    if (!mounted) return;
    _closeAreas();
    _reload();
  }

  Future<void> _openPick(SessionOccurrence today, SessionPick pick) async {
    if (!await _openAreaOfNote(pick.note) || !mounted) return;
    await openPick(context, widget.notes, today, pick);
    if (!mounted) return;
    _closeAreas();
    _reload();
  }

  /// "Another one" on the pick shown in place of the pick [read] of the
  /// last read: the pick it swaps in shows at once, before the read off
  /// the UI thread is in (obf-1367), as a tapped box does (#207).
  void _anotherPick(SessionOccurrence today, SessionPick pick, String read) {
    final next = _sessions.another(
      today.session.id,
      today.occurrence,
      pick.noteId,
    );
    if (next != null) {
      final store = widget.notes.store;
      setState(
        () => _swapped[_swapKey(today, read)] = SessionPick(
          noteId: next,
          note: widget.notes.byId(next),
          tally: Tallies(store).byNote(next),
          entries: const [],
        ),
      );
    }
    _reload();
  }

  /// The key of the pick [noteId] of [today] as the last read had it.
  static String _swapKey(SessionOccurrence today, String noteId) =>
      '${today.session.id}@${today.occurrence.key}/$noteId';

  /// An Occurrence's group (#208): its box, time and title as the
  /// heading, and under it a Session's picks or a Checklist Routine's
  /// Lines, each with its box.
  Widget _occurrenceRow(AppLocalizations t, String locale, PlacedRow placed) {
    final (:row, :area, :masked, :picks, :lines, :session) = placed;
    final note = row.note;
    // Done from the entries of every pick, or from every Line checked,
    // stays checked.
    final complete =
        (picks?.today.complete ?? false) || (lines?.list.allChecked ?? false);
    // As tapped here while the Agenda reads again (#207).
    final tapped = _tap(
      _boxKey(routine: row.routine.id, occurrence: row.occurrence),
    );
    final done = tapped ?? (row.done != null || complete);
    // A Session's box only shows Done: its picks make it (#208).
    final checks = !complete && session == null;
    return AgendaGroup(
      key: ValueKey('row-${row.routine.id}@${row.occurrence.key}'),
      // A Masked row tells nothing of its Area either.
      area: masked ? null : area,
      lead: AgendaBox(
        value: done,
        label: t.markDone,
        onChanged: checks ? (_) => _toggle(row) : null,
      ),
      time: occurrenceTime(t, locale, row.occurrence),
      title: masked
          ? maskedText(t, locale, row.routine, row.occurrence)
          : note == null
          ? t.noteGone
          : noteText(t, note),
      // A skipped one stays struck for the day, as a Done one (#269).
      struck: tapped ?? (row.done != null || row.skipped != null),
      under: _answeredUnder(t, row, tapped) ?? _sessionUnder(t, placed),
      marks: [
        if (row.routine.isReminder)
          Icon(
            Icons.notifications_outlined,
            size: 18,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            semanticLabel: t.reminder,
          ),
      ],
      onTap: () => _openRow(row),
      onMenu: _rowMenu(row),
      menuKey: ValueKey('row-menu-${row.routine.id}'),
      entries: [..._sessionPicks(t, placed), ..._routineLines(placed)],
      marked: _marks(row) ? _markKey : null,
    );
  }

  /// What shows under the title of an Occurrence Not today answered
  /// (#269): that it was skipped, or that it comes tomorrow instead, as
  /// long as it is not Done; that it came from the day before on the one
  /// Tomorrow added.
  Widget? _answeredUnder(AppLocalizations t, AgendaRow row, bool? tapped) {
    final done = tapped ?? row.done != null;
    if (row.skipped != null && !done) {
      return Text(
        row.routine.tomorrow.contains(row.occurrence.key)
            ? t.occurrenceTomorrowInstead
            : t.occurrenceSkipped,
        key: ValueKey('row-skipped-${row.routine.id}@${row.occurrence.key}'),
      );
    }
    if (row.moved) {
      return Text(
        t.occurrenceFromDayBefore,
        key: ValueKey('row-moved-${row.routine.id}@${row.occurrence.key}'),
      );
    }
    return null;
  }

  /// What shows under a Session's title: on later days how many it
  /// picks, today that there is nothing left to pick; nothing on a Masked
  /// row.
  Widget? _sessionUnder(AppLocalizations t, PlacedRow placed) {
    final (:row, :masked, :session, :picks, area: _, lines: _) = placed;
    if (masked || session == null) return null;
    if (picks == null) {
      return Text(t.sessionPicks(session.countOn(row.occurrence.day)));
    }
    if (picks.today.picks.isEmpty) {
      return Text(
        t.sessionNothingToPick,
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    return null;
  }

  /// Today's picks of a Session under its title, each with its box, which
  /// shows whether it has an entry; the box and the words open its entry
  /// form, and "Another one" goes under each without an entry while it
  /// swaps; nothing on a Masked row.
  List<Widget> _sessionPicks(AppLocalizations t, PlacedRow placed) {
    final (:masked, :picks, row: _, session: _, area: _, lines: _) = placed;
    if (masked || picks == null) return const [];
    final (:today, masked: hidden, :opens, :swaps) = picks;
    final decimal = decimalSign(context);
    return [
      for (final (i, read) in agendaPicks(picks, hidesChecked: _hidesChecked))
        for (final pick in [
          _swapped[_swapKey(today, read.noteId)] ?? read,
        ]) ...[
          AgendaEntry(
            key: ValueKey('session-pick-${pick.noteId}'),
            boxKey: ValueKey('session-check-${pick.noteId}'),
            text: hidden[i]
                ? t.maskedTally
                : pickText(t, pick, _system, decimal),
            checked: pick.done,
            onBox: opens[i] ? () => _openPick(today, pick) : null,
            onTap: opens[i] ? () => _openPick(today, pick) : null,
          ),
          // The control goes below its text.
          if (swaps && !pick.done)
            Padding(
              padding: EdgeInsets.only(left: AgendaSizes.of(context).indent),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: ValueKey('session-another-${pick.noteId}'),
                  onPressed: () => _anotherPick(today, pick, read.noteId),
                  icon: const Icon(Icons.swap_horiz),
                  label: Text(t.sessionAnother),
                ),
              ),
            ),
        ],
    ];
  }

  /// The Lines of a Routine spawned from a Checklist under its title, as
  /// checked for this Occurrence, checkable where this Device may check
  /// it off, on every day shown; a tap on one's words opens the Note as
  /// the heading does (#270). Nothing on a Masked row.
  List<Widget> _routineLines(PlacedRow placed) {
    final (:row, :masked, :lines, area: _, session: _, picks: _) = placed;
    if (masked || lines == null) return const [];
    final (:list, :checks) = lines;
    return [
      KeyedSubtree(
        key: ValueKey('row-checklist-${row.routine.id}@${row.occurrence.key}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final line in agendaLines(list, hidesChecked: _hidesChecked))
              if (_tap(
                        _boxKey(
                          routine: row.routine.id,
                          occurrence: row.occurrence,
                          line: line.id,
                        ),
                      ) ??
                      line.checked
                  case final checked)
                _lineEntry(
                  line,
                  checked: checked,
                  onBox: checks
                      ? () => _checkLine(row, line.id, !checked)
                      : null,
                  onTap: () => _openRow(row),
                ),
          ],
        ),
      ),
    ];
  }

  /// A Checklist's Line as an entry, a Line under another one step
  /// further in.
  Widget _lineEntry(
    Line line, {
    required bool checked,
    required VoidCallback? onBox,
    required VoidCallback onTap,
  }) => AgendaEntry(
    boxKey: ValueKey('checklist-check-${line.id}'),
    textKey: ValueKey('checklist-line-${line.id}'),
    text: line.text,
    checked: checked,
    depth: line.inGroup ? 1 : 0,
    onBox: onBox,
    onTap: onTap,
  );

  /// The title of the list [note]: its first line, else [fallback].
  String _listTitle(AppLocalizations t, Note note, String fallback) =>
      switch (noteText(t, note).trim().split('\n').first.trim()) {
        '' => fallback,
        final title => title,
      };

  /// A Shopping List's group today (#208): its name as the heading, with
  /// no box, and its open Lines under it, then those checked today struck
  /// for the day (#276), each with its box, which checks or unchecks it;
  /// or, as chosen for it or Masked, the heading alone with how many are
  /// open. A tap opens the list, on the heading in a new Line (#276).
  Widget _shoppingRow(AppLocalizations t, ShoppingRow shopping) {
    final (:note, :area, :masked, :lines, :struck, :count, :checks) = shopping;
    final title = _listTitle(t, note, t.shoppingHeading);
    return AgendaGroup(
      key: ValueKey('shopping-row-${note.id}'),
      area: masked ? null : area,
      lead: AgendaGroup.icon(context, Icons.shopping_cart_outlined),
      title: lines.isNotEmpty
          ? title
          : t.shoppingRowOpen(masked ? t.maskedShoppingList : title, count),
      onTap: () => _openList(note, newLine: true),
      entries: [
        for (final line in lines)
          if (_tap(_boxKey(line: line.id)) ?? struck.contains(line.id)
              case final checked)
            AgendaEntry(
              key: ValueKey('shopping-line-${line.id}'),
              boxKey: ValueKey('shopping-check-${line.id}'),
              text: line.text,
              checked: checked,
              onBox: checks ? () => _checkShopping(line.id, !checked) : null,
              onTap: () => _openList(note),
            ),
      ],
    );
  }

  /// A Checklist's group today (#208), as a Shopping List's: its name as
  /// the heading, with no box, and its open Lines under it with those
  /// checked today struck for the day (#276), each with its box; without
  /// Lines, as a Masked one, the heading alone with the count, "Private
  /// Checklist: 3 of 7 open". A tap opens the list, on the heading in a
  /// new Line (#276).
  Widget _checklistRow(AppLocalizations t, ChecklistRow row) {
    final (:note, :area, :masked, :list, :lines, :checks) = row;
    final title = _listTitle(t, note, t.checklistHeading);
    return AgendaGroup(
      key: ValueKey('checklist-row-${note.id}'),
      area: masked ? null : area,
      lead: AgendaGroup.icon(context, Icons.checklist),
      title: lines.isNotEmpty
          ? title
          : t.checklistRowOpen(
              masked ? t.maskedChecklist : title,
              list.openCount,
              list.count,
            ),
      onTap: () => _openList(note, newLine: true),
      entries: [
        for (final line in lines)
          if (_tap(_boxKey(line: line.id)) ?? line.checked case final checked)
            _lineEntry(
              line,
              checked: checked,
              onBox: checks ? () => _checkListLine(line.id, !checked) : null,
              onTap: () => _openList(note),
            ),
      ],
    );
  }

  /// An appointment's row: read only, marked with its calendar's icon,
  /// colour and name; a tap unfolds its place and description, and its ⋮
  /// or a long press offers "Copy into a Note".
  Widget _appointmentRow(
    AppLocalizations t,
    String locale,
    AppointmentPiece piece,
  ) {
    final unfolded = _unfoldedAppointments.contains(piece.key);
    return AgendaAppointmentRow(
      key: ValueKey('appointment-${piece.key}'),
      piece: piece,
      calendar: _readCalendars[piece.appointment.calendarId],
      time: pieceTime(t, locale, piece),
      unfolded: unfolded,
      onTap: () => setState(
        () => unfolded
            ? _unfoldedAppointments.remove(piece.key)
            : _unfoldedAppointments.add(piece.key),
      ),
      onMenu: (at) => _showAppointmentMenu(piece.appointment, at),
    );
  }

  Future<void> _showAppointmentMenu(Appointment appointment, Offset at) async {
    final t = context.t;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final copy = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromRect(
        overlay.globalToLocal(at) & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          key: const ValueKey('appointment-copy'),
          value: true,
          child: Row(
            children: [
              const Icon(Icons.note_add_outlined),
              const SizedBox(width: 12),
              Flexible(child: Text(t.appointmentCopy)),
            ],
          ),
        ),
      ],
    );
    if (copy != true || !mounted) return;
    _copyAppointment(appointment);
  }

  /// Makes a new Note of [appointment]'s details, Unsorted and nudged as
  /// a Note captured without a choice; its card shows on top with its
  /// enrich options. The appointment stays as it is.
  void _copyAppointment(Appointment appointment) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final note = widget.notes.capture(
      appointmentNoteText(t, locale, appointment, deviceWallClock),
      nudgeIn: Notes.defaultNudge,
    );
    _capturedId = note.id;
    _compactId = null;
    _reload();
  }

  void _toggleFrog(Frog frog) {
    final key = _boxKey(frog: frog.id);
    final done = _tap(key) ?? frog.isDone;
    _tick(key, !done, () {
      done ? _frogs.unmarkDone(frog.id) : _frogs.markDone(frog.id);
    });
  }

  void _anotherFrog(Frog frog) {
    _frogs.another(deviceWallClock, frog.id);
    _reload();
  }

  Future<void> _openFrogNote(Note note) async {
    if (!await _openAreaOfNote(note) || !mounted) return;
    await openNote(context, widget.notes, widget.places, note);
    if (!mounted) return;
    _closeAreas();
    _reload();
  }

  Future<void> _openFrogs() async {
    await openFrogs(context, widget.notes, widget.places);
    if (!mounted) return;
    _closeAreas();
    _reload();
  }

  Future<void> _file(Note note) async {
    await fileNote(context, widget.notes, widget.places, note);
    if (!mounted) return;
    _reload();
  }

  Future<void> _merge(Note note) async {
    await mergeNote(context, widget.notes, widget.places, note);
    if (!mounted) return;
    _reload();
  }

  Future<void> _open(Note note) async {
    await openNote(context, widget.notes, widget.places, note);
    if (!mounted) return;
    _reload();
  }

  Future<void> _schedule(Note note, Spawn spawn) async {
    await spawnFromNote(
      context,
      widget.notes,
      widget.places,
      note,
      spawn: spawn,
    );
    if (!mounted) return;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final captured = _captured;
    // Read only when its compact view shows.
    final glances = CardGlances.inContext(context, widget.notes.store);
    List<Widget> rows(List<DayEntry> entries) => [
      for (final entry in entries)
        if (entry.piece case final piece?)
          _appointmentRow(t, locale, piece)
        else if (entry.row case final placed?)
          _occurrenceRow(t, locale, placed)
        else if (entry.shopping case final shopping?)
          _shoppingRow(t, shopping)
        else if (entry.checklist case final checklist?)
          _checklistRow(t, checklist),
    ];
    // A day's heading, a tap folding or unfolding its rows; folded, it
    // says how many it holds (obf-1305).
    Widget dayHeading(
      Day day,
      String text,
      List<DayEntry> entries, {
      Key? key,
    }) {
      final folded = _folded(day);
      return _DayHeading(
        key: key ?? ValueKey('agenda-day-$day'),
        text: folded ? t.agendaDayFolded(text, entries.length) : text,
        folded: folded,
        onTap: () => _toggleFold(day),
      );
    }

    // Swipe left opens the notes browser, as the Dashboard's Areas does:
    // the pages' own swipe (HomePages). The tips wait for the first rows,
    // which say whether today is quiet and Quiet today or End quiet day
    // shows in the bar (obf-1214, obf-1304).
    return _TipsWait(
      held: _days == null,
      child: TagSearchScope(
        onSearch: _searchTag,
        child: Scaffold(
          appBar: pageBar(
            context,
            // The brain and the app's name went to the Dashboard's bar
            // (obf-1308).
            title: t.agenda,
            // Back to the Dashboard, as the system's back and a swipe right
            // go (obf-1311); on the big screen too, as the Areas list's back
            // to the Agenda stays there beside the sidebar.
            onBack: widget.pager.showDashboard,
            actions: [
              // What does not fit goes into ⋮, All Routines first (UI
              // laws, "The bar", obf-1185). The folder, Ask and the
              // Profile left the bar (obf-1276, obf-1279): the Areas list
              // is the Dashboard's button and the swipe; Running is a
              // Dashboard button (obf-1306).
              BarAction(
                key: const ValueKey('allRoutines'),
                label: t.allRoutinesTitle,
                onPressed: _openAllRoutines,
                icon: Icons.format_list_bulleted,
                foldsFirst: true,
              ),
              // The month calendar, whose bar leads to the Calendar page.
              BarAction(
                key: const ValueKey('monthCalendar'),
                label: t.monthCalendarTitle,
                onPressed: _openMonth,
                icon: Icons.calendar_month_outlined,
              ),
              // Makes today quiet, and while it is ends it, as End on the
              // quiet day's line does (obf-1044, obf-1304); its tip only
              // where it makes today quiet.
              if (_quietUntil == null)
                BarAction(
                  key: const ValueKey('quietToday'),
                  label: t.quietToday,
                  onPressed: _quietToday,
                  icon: Icons.notifications_off_outlined,
                  spotlight: 'agenda-quiet',
                )
              else
                BarAction(
                  key: const ValueKey('quietToday'),
                  label: t.endQuietDay,
                  onPressed: _endQuietDay,
                  icon: Icons.notifications_active_outlined,
                ),
            ],
          ),
          // Where the list is, for a notification tap to scroll it.
          body: NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) {
              if (notification.depth == 0) _listContext = notification.context;
              return false;
            },
            child: ListView(
              // The bar took the status bar's height: read here, above the
              // Scaffold, it would come again under the bar as an empty
              // band (obf-1318).
              padding: clearOfFloatingButtons(
                context,
                const EdgeInsets.only(top: 8),
              ).copyWith(top: 8),
              children: [
                // First in the Agenda's order (obf-1044).
                if (_quietUntil != null) _QuietDayLine(onEnd: _endQuietDay),
                if (widget.alarms.missing.isNotEmpty)
                  _AlarmsBanner(onTap: _setUp),
                if (!_missed.isEmpty)
                  MissedSummaryCard(
                    summary: _missed,
                    masks: _locks.masks,
                    onCheck: _checkMissed,
                    ticked: (routine, occurrence) =>
                        _tap(
                          _boxKey(routine: routine.id, occurrence: occurrence),
                        ) ??
                        false,
                    onSeen: _seen,
                    marked: switch (_marked) {
                      (:final occurrence, where: AgendaFound.missed) =>
                        occurrence,
                      _ => null,
                    },
                    markKey: _markKey,
                  ),
                if (_unsorted > 0)
                  Spotlight(
                    id: 'agenda-unsorted',
                    child: _CountBanner(
                      bannerKey: const ValueKey('unsortedBanner'),
                      icon: Icons.move_to_inbox,
                      text: t.unsortedBanner(_unsorted),
                      onTap: _openUnsorted,
                    ),
                  ),
                if (_waiting > 0)
                  _CountBanner(
                    bannerKey: const ValueKey('sentItemsWaiting'),
                    icon: Icons.mark_email_unread_outlined,
                    text: t.sentItemsWaiting(_waiting),
                    onTap: _openHeld,
                  ),
                if (_offers > 0)
                  _CountBanner(
                    bannerKey: const ValueKey('areaOffersWaiting'),
                    icon: Icons.group_add_outlined,
                    text: t.areaOffersWaiting(_offers),
                    onTap: _openOffers,
                  ),
                if (captured != null) ...[
                  _Heading(t.justCaptured),
                  NoteCard(
                    note: captured.note,
                    when: numericDate(locale).add_Hm(),
                    area: captured.area,
                    topic: captured.topic,
                    showPlace: true,
                    onFile: () => _file(captured.note),
                    onMerge: () => _merge(captured.note),
                    merges: () => widget.notes.kindMerges(captured.note.id),
                    // Only a Manager spawns in a Shared Area (ADR 0013).
                    onSchedule: captured.schedules
                        ? (spawn) => _schedule(captured.note, spawn)
                        : null,
                    actions: noteActions(
                      context,
                      widget.notes,
                      captured,
                      _reload,
                      onEdit: () => _open(captured.note),
                    ),
                    full: _compactId != captured.note.id,
                    sections: () => widget.notes.sections(captured.note.id),
                    checklist: (
                      read: () =>
                          Checklists(widget.notes.store)
                              .shownNow(captured.note.id, deviceWallClock),
                      lists: Checklists(widget.notes.store),
                    ),
                    shopping: (
                      read: () =>
                          ShoppingLists(widget.notes.store)
                              .byNote(captured.note.id, deviceWallClock),
                      lists: ShoppingLists(widget.notes.store),
                    ),
                    tally: widget.notes,
                    session: widget.notes,
                    person: widget.notes,
                    account: widget.notes,
                    login: widget.notes,
                    kind: () =>
                        NoteKinds(widget.notes.store).of(captured.note.id),
                    glance: () => glances.of(captured.note.id),
                    boxes: boxTicks(widget.notes, captured, _reload),
                    onTable: tableEdit(widget.notes, captured, _reload),
                    onTap: () => setState(
                      () => _compactId = _compactId == captured.note.id
                          ? null
                          : captured.note.id,
                    ),
                    onEdit: () => _open(captured.note),
                  ),
                ],
                // Nothing of the days before their first read is in (#207):
                // no "Nothing planned" that is not so.
                if (_days case final days?) ...[
                  Spotlight(
                    id: 'agenda-today',
                    child: dayHeading(
                      days.today,
                      t.agendaToday,
                      _today,
                      key: _todayKey,
                    ),
                  ),
                  if (_folded(days.today))
                    ...const <Widget>[]
                  else if (_today.isEmpty)
                    BrowserEmpty(text: t.nothingToday)
                  else
                    ...rows(_today),
                  // Under what is due, never above it (#101).
                  if (_frogsToday case final frogs?
                      when _days?.showsFrogs(frogs) ?? frogs.visible) ...[
                    _FrogsHeading(onTap: _openFrogs),
                    for (final (:placed, :masked) in _frogRows)
                      FrogRow(
                        key: ValueKey('frog-${placed.frog.id}'),
                        frog: placed.frog,
                        // A Masked row tells nothing of its Area either.
                        area: masked ? null : placed.area,
                        title: masked ? t.maskedFrog : noteText(t, placed.note),
                        done: _tap(_boxKey(frog: placed.frog.id)),
                        onToggle: widget.notes.store.mayCheckOff(placed.frog.id)
                            ? () => _toggleFrog(placed.frog)
                            : null,
                        onTap: () => _openFrogNote(placed.note),
                        onMenu: (at) =>
                            frogMenu(context, _frogs, placed.frog, at),
                        onAnother: frogs.canSwap && !frogs.eaten
                            ? () => _anotherFrog(placed.frog)
                            : null,
                      ),
                  ],
                  // The visible gap between today and tomorrow, as between
                  // the days after (obf-1137).
                  const SizedBox(height: 16),
                  Opacity(
                    opacity: AgendaScreen.tomorrowOpacity,
                    child: Column(
                      children: [
                        dayHeading(days.tomorrow, t.agendaTomorrow, _tomorrow),
                        // Only today's empty day tells how to capture.
                        if (_folded(days.tomorrow))
                          ...const <Widget>[]
                        else if (_tomorrow.isEmpty)
                          _NothingPlanned(t.nothingPlanned)
                        else
                          ...rows(_tomorrow),
                      ],
                    ),
                  ),
                  // The days after, each under its weekday and date; one with
                  // nothing due still shows.
                  for (final (i, (:day, rows: later)) in _later.indexed) ...[
                    const SizedBox(height: 16),
                    Opacity(
                      opacity: AgendaScreen.tomorrowOpacity,
                      child: Column(
                        children: [
                          // The tip of the folds on the first day after
                          // tomorrow, folded at first (obf-1305).
                          if (i == 0)
                            Spotlight(
                              id: 'agenda-fold',
                              child: dayHeading(
                                day,
                                t.agendaDay(day.wall),
                                later,
                              ),
                            )
                          else
                            dayHeading(day, t.agendaDay(day.wall), later),
                          if (_folded(day))
                            ...const <Widget>[]
                          else if (later.isEmpty)
                            _NothingPlanned(t.nothingPlanned)
                          else
                            ...rows(later),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          // Makes a Reminder, a Routine or a Session, never a Note
          // (obf-1304): capture is the Dashboard's (obf-1277).
          floatingActionButton: Spotlight(
            id: 'agenda-add',
            child: Builder(
              builder: (button) => TapMarked(
                child: FloatingActionButton(
                  key: const ValueKey('agenda-plus'),
                  heroTag: 'agenda-plus',
                  tooltip: t.agendaPlus,
                  onPressed: () => unawaited(_plus(button)),
                  child: const Icon(Icons.add),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Holds the tips while [held] and while the page is held from above, as
/// the pages hold the one not shown. It reads the hold above itself, so a
/// swipe that changes it rebuilds this alone, not the Agenda.
class _TipsWait extends StatelessWidget {
  final bool held;
  final Widget child;

  const _TipsWait({required this.held, required this.child});

  @override
  Widget build(BuildContext context) =>
      SpotlightHold(held: held || SpotlightHold.of(context), child: child);
}

/// The red banner while alarms lack a permission; tapping it opens the
/// setup.
class _AlarmsBanner extends StatelessWidget {
  final VoidCallback onTap;

  const _AlarmsBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: scheme.error,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.alarm_off, color: scheme.onError),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.t.alarmsBanner,
                    style: TextStyle(color: scheme.onError),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Quiet day until midnight" while today is quiet, with End (obf-1044);
/// drawn as the count lines are.
class _QuietDayLine extends StatelessWidget {
  final VoidCallback onEnd;

  const _QuietDayLine({required this.onEnd});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = context.t;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        key: const ValueKey('quietDayLine'),
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 8, 4),
          child: Row(
            children: [
              Icon(
                Icons.notifications_off_outlined,
                color: scheme.onSecondaryContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  t.quietDayLine,
                  style: TextStyle(color: scheme.onSecondaryContainer),
                ),
              ),
              TextButton(
                key: const ValueKey('quietDayEnd'),
                onPressed: onEnd,
                child: Text(t.quietDayEnd),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "x Unsorted" while Notes wait to be sorted, or "x Sent Items
/// waiting"; tapping it opens them.
class _CountBanner extends StatelessWidget {
  /// Finds the banner itself.
  final Key bannerKey;
  final IconData icon;
  final String text;
  final VoidCallback onTap;

  const _CountBanner({
    required this.bannerKey,
    required this.icon,
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        key: bannerKey,
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, color: scheme.onSecondaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(color: scheme.onSecondaryContainer),
                  ),
                ),
                Icon(Icons.chevron_right, color: scheme.onSecondaryContainer),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A section title of the Agenda.
class _Heading extends StatelessWidget {
  final String text;

  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// The heading of a day on the Agenda (obf-1305): a button whose tap
/// folds the day's rows or unfolds them, its chevron and a screen reader
/// saying which it is.
class _DayHeading extends StatelessWidget {
  final String text;
  final bool folded;
  final VoidCallback onTap;

  const _DayHeading({
    required this.text,
    required this.folded,
    required this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
    child: Semantics(
      button: true,
      expanded: !folded,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Icon(
                folded ? Icons.expand_more : Icons.expand_less,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The heading of the "Eat a frog" section, with the frog; tapping it
/// opens the Frog view.
class _FrogsHeading extends StatelessWidget {
  final VoidCallback onTap;

  const _FrogsHeading({required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
    child: InkWell(
      key: const ValueKey('frogsHeading'),
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Row(
          children: [
            const FrogIcon(),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.t.eatAFrog,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    ),
  );
}

/// The line under a day with nothing due.
class _NothingPlanned extends StatelessWidget {
  final String text;

  const _NothingPlanned(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
    ),
  );
}

/// A calendar appointment's part on one day as an embossed row, read
/// only: its calendar's colour down the side and its icon, its time, its
/// title, its calendar's name, and ⋮; no box, as nothing here checks it
/// off. A tap unfolds its place and description, or folds them again; a
/// long press opens [onMenu] where the finger is, and ⋮ opens it at the
/// button; without [onMenu], as on the month calendar, it has neither.
class AgendaAppointmentRow extends StatelessWidget {
  final AppointmentPiece piece;

  /// Its calendar, when the calendar told it.
  final ReadCalendar? calendar;
  final String time;
  final bool unfolded;
  final VoidCallback onTap;
  final void Function(Offset at)? onMenu;

  const AgendaAppointmentRow({
    super.key,
    required this.piece,
    required this.calendar,
    required this.time,
    required this.unfolded,
    required this.onTap,
    this.onMenu,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final appointment = piece.appointment;
    final calendar = this.calendar;
    final colour = calendar == null
        ? scheme.onSurfaceVariant
        : calendarColour(calendar.colour);
    final location = appointment.location.trim();
    final description = appointment.description.trim();
    final dim = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final sizes = AgendaSizes.of(context);
    final onMenu = this.onMenu;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: sizes.gap),
      child: Embossed(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          // The row's ink shows on the card, not under it.
          child: Material(
            type: MaterialType.transparency,
            child: GestureDetector(
              onLongPressStart: onMenu == null
                  ? null
                  : (details) => onMenu(details.globalPosition),
              child: InkWell(
                onTap: onTap,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: colour, width: 6)),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 2, 0, 2),
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_note_outlined,
                        color: colour,
                        semanticLabel: t.appointmentFromCalendar(
                          calendar?.name ?? '',
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Its words grow with the text size (#326, obf-1019).
                      Expanded(
                        child: ContentText(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(time, style: text.labelLarge),
                                Text(
                                  appointmentTitle(t, appointment),
                                  maxLines: unfolded ? null : 2,
                                  overflow: unfolded
                                      ? null
                                      : TextOverflow.ellipsis,
                                  style: text.bodyLarge,
                                ),
                                if (calendar != null)
                                  Text(calendar.name, style: text.labelSmall),
                                if (unfolded && location.isNotEmpty)
                                  Text(
                                    t.appointmentPlace(location),
                                    style: dim,
                                  ),
                                if (unfolded && description.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(description, style: dim),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // The same menu as the long press, at the button.
                      if (onMenu != null)
                        Builder(
                          builder: (button) => IconButton(
                            key: ValueKey('appointment-menu-${piece.key}'),
                            tooltip: t.more,
                            // 40 by 40, as the boxes (#208).
                            style: sizes.button,
                            icon: const Icon(Icons.more_vert),
                            onPressed: () {
                              final box =
                                  button.findRenderObject() as RenderBox?;
                              if (box == null) return;
                              onMenu(
                                box.localToGlobal(
                                  box.size.bottomLeft(Offset.zero),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
