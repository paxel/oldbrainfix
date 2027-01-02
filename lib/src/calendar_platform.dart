import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'failure_dialog.dart';
import 'l10n.dart';
import 'pictograms.dart';
import 'schedule_text.dart';

/// The platform seam for calendars: the calendar app's own insert
/// screen, which needs no calendar permission, and handing a file to
/// another app (android/…/CalendarExport.kt). Widget tests hand in a
/// fake.
abstract interface class CalendarPlatform {
  /// Whether this Device has calendar apps to add to and share with; the
  /// calendar buttons only show where it has.
  bool get available;

  /// Opens the calendar app filled in with [event]; false when there is
  /// none.
  Future<bool> insert(CalendarEvent event);

  /// Offers [ics] as the calendar file [name] to the app the user picks;
  /// false when no app can take it.
  Future<bool> share(String name, String ics);
}

/// No calendar: the default where none is handed in.
class NoCalendar implements CalendarPlatform {
  const NoCalendar();

  @override
  bool get available => false;

  @override
  Future<bool> insert(CalendarEvent event) async => false;

  @override
  Future<bool> share(String name, String ics) async => false;
}

/// Android's insert intent and share chooser behind the app's method
/// channel; no Google library, no calendar permission.
class AndroidCalendar implements CalendarPlatform {
  static const _channel = MethodChannel('io.github.paxel.oldbrainfix/calendar');

  const AndroidCalendar();

  @override
  bool get available => true;

  @override
  Future<bool> insert(CalendarEvent event) => _ask('insert', {
    'title': event.summary,
    'description': event.description,
    'start': event.start?.key,
    'rule': event.rule,
    'minutes': CalendarEvent.length.inMinutes,
  });

  @override
  Future<bool> share(String name, String ics) => _ask('share', {
    'name': name,
    'bytes': Uint8List.fromList(utf8.encode(ics)),
    'type': 'text/calendar',
  });

  static Future<bool> _ask(String method, Map<String, Object?> args) async {
    try {
      return await _channel.invokeMethod<bool>(method, args) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// Hands the app's [CalendarPlatform] down to every screen.
class CalendarScope extends InheritedWidget {
  final CalendarPlatform calendar;

  const CalendarScope({
    super.key,
    required this.calendar,
    required super.child,
  });

  /// The app's [CalendarPlatform]; read once, so it does not listen.
  static CalendarPlatform of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<CalendarScope>()?.calendar ??
      const NoCalendar();

  @override
  bool updateShouldNotify(CalendarScope oldWidget) =>
      calendar != oldWidget.calendar;
}

/// The name of an exported calendar file.
const calendarFileName = 'oldbrainfix.ics';

/// The calendar events of [routine], titled with its Note's text.
List<CalendarEvent> eventsOf(
  BuildContext context,
  Routines routines,
  Routine routine,
) {
  final t = context.t;
  final note = routines.note(routine);
  return routineEvents(
    routine,
    note == null ? t.noteGone : noteCalendarText(t, note),
  );
}

/// One choice of a calendar menu: what it says and what it does.
typedef CalendarChoice = ({String label, Future<void> Function() run});

/// The choices to add each of [routine]'s events to the calendar, and
/// none when it has no event.
List<CalendarChoice> addChoices(
  BuildContext context,
  Routines routines,
  Routine routine,
) {
  final t = context.t;
  final locale = Localizations.localeOf(context).toString();
  final repeat = repeatText(t, locale, routine.schedule);
  return [
    for (final event in eventsOf(context, routines, routine))
      (
        label: t.addToCalendarAt(
          '$repeat · ${switch (event.start?.time) {
            null => t.allDay,
            final time => clockText(locale, time),
          }}',
        ),
        run: () => addToCalendar(context, event),
      ),
  ];
}

/// Opens the calendar app filled in with [event]; announces a failure
/// when there is none, why behind the tap.
Future<void> addToCalendar(BuildContext context, CalendarEvent event) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  if (await CalendarScope.of(context).insert(event)) return;
  announceFailureWith(
    announcements,
    navigator,
    t.calendarEventNotAdded,
    title: t.calendarEventNotAddedTitle,
    cause: t.noCalendarApp,
    fix: t.noCalendarAppFix,
    details: 'calendar event: no calendar app took it',
  );
}

/// Offers [events] as one calendar file, made at the store's now;
/// announces a failure when no app can take it, why behind the tap.
Future<void> shareCalendarFile(
  BuildContext context,
  Store store,
  Iterable<CalendarEvent> events,
) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final ics = writeIcs(
    events,
    stamp: store.clock(),
    allDayFrom: store.allDayFrom,
  );
  if (await CalendarScope.of(context).share(calendarFileName, ics)) return;
  _announceFileNotShared(t, announcements, navigator);
}

/// Offers [list] as one calendar file, made at the store's now, each
/// titled with its Note's text: every one for Export, or one Routine as
/// its whole series or one Reminder for Share. Announces a failure when
/// no app can take it, why behind the tap.
Future<void> shareRoutinesFile(
  BuildContext context,
  Routines routines,
  List<Routine> list,
) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final ics = routinesIcs(
    list,
    (routine) {
      final note = routines.note(routine);
      return note == null ? t.noteGone : noteCalendarText(t, note);
    },
    stamp: routines.store.clock(),
    allDayFrom: routines.store.allDayFrom,
  );
  if (await CalendarScope.of(context).share(calendarFileName, ics)) return;
  _announceFileNotShared(t, announcements, navigator);
}

/// Announces that no app took the calendar file, why behind the tap.
void _announceFileNotShared(
  AppLocalizations t,
  Announcements? announcements,
  NavigatorState navigator,
) => announceFailureWith(
  announcements,
  navigator,
  t.calendarFileNotShared,
  title: t.calendarFileNotSharedTitle,
  cause: t.nothingTakesCalendarFile,
  fix: t.calendarFileFix,
  details: 'calendar file: no app took it',
);

/// The calendar button of an app bar: does its only choice at once, or
/// opens a menu of [choices] where the finger is. Nothing shows without
/// a calendar or without choices.
class CalendarButton extends StatelessWidget {
  final List<CalendarChoice> Function() choices;

  const CalendarButton({super.key, required this.choices});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    if (!CalendarScope.of(context).available) return const SizedBox.shrink();
    return IconButton(
      tooltip: t.calendarTooltip,
      icon: ActionIcon(Icon(Icons.event_note_outlined), t.calendarTooltip),
      onPressed: () => _pressed(context),
    );
  }

  Future<void> _pressed(BuildContext context) =>
      runCalendarChoice(context, choices());
}

/// Does the only one of [all] at once, or opens a menu of them where
/// [button] is and does the one picked.
Future<void> runCalendarChoice(
  BuildContext button,
  List<CalendarChoice> all,
) async {
  if (all.isEmpty) return;
  if (all.length == 1) return all.single.run();
  final box = button.findRenderObject() as RenderBox?;
  final overlay = Overlay.of(button).context.findRenderObject() as RenderBox?;
  if (box == null || overlay == null) return;
  final at = box.localToGlobal(box.size.bottomLeft(Offset.zero));
  final index = await showMenu<int>(
    context: button,
    position: RelativeRect.fromRect(
      overlay.globalToLocal(at) & Size.zero,
      Offset.zero & overlay.size,
    ),
    items: [
      for (final (i, choice) in all.indexed)
        PopupMenuItem(
          value: i,
          child: ActionWords(
            Icons.event_available_outlined,
            Text(choice.label),
          ),
        ),
    ],
  );
  if (index == null || !button.mounted) return;
  await all[index].run();
}
