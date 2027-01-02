import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'failure_dialog.dart';
import 'l10n.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart' show deviceWallClock;
import 'schedule_text.dart';
import 'system_bars.dart';

/// Imports the calendar file [bytes], attached to the Note [noteId], as
/// Reminders (obf-1407), once its preview ([CalendarImportScreen]) was
/// answered with Import, and says at the top how many were made. A file
/// that is no calendar, one without an event, and an Import refused after
/// all are announced. The Attachment stays as it is.
Future<void> importCalendarBytes(
  BuildContext context,
  Store store,
  String noteId,
  Uint8List bytes,
) async {
  final t = context.t;
  final announcements = AnnouncementsScope.of(context);
  final navigator = Navigator.of(context);
  final files = CalendarFiles(store);
  // Read here: what is here already is asked of the store.
  final events = files.read(bytes, wallClock: deviceWallClock);
  if (events == null) {
    announcements?.announce(t.calendarNotRead);
    return;
  }
  if (events.isEmpty) {
    announcements?.announce(t.attachmentImportNoEvents);
    return;
  }
  final yes = await navigator.push(
    MaterialPageRoute<bool>(
      builder: (_) => CalendarImportScreen(events: events),
    ),
  );
  if (yes != true) return;
  final List<String> made;
  try {
    made = files.importInto(noteId, bytes, wallClock: deviceWallClock);
  } on Object catch (e) {
    // The Note went to the trash, or its Area is no longer this Device's
    // to manage, while the preview was open.
    announceFailureWith(
      announcements,
      navigator,
      t.importFailedTitle,
      title: t.importFailedTitle,
      cause: t.attachmentNotMovedCause,
      fix: t.nothingLostFix,
      details: 'calendar: $e',
    );
    return;
  }
  announcements?.announce(
    made.isEmpty
        ? t.attachmentImportNoEvents
        : t.attachmentImportedEvents(made.length),
  );
}

/// The preview of a calendar file's Import (obf-1407): the [events] that
/// become Reminders, each with when it happens, then those that do not,
/// each with the reason. Import and Cancel stand over the list, which may
/// be long; without an event to import there is no Import. Pops with true
/// on Import.
class CalendarImportScreen extends StatelessWidget {
  final List<CalendarFileEvent> events;

  const CalendarImportScreen({super.key, required this.events});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final locale = Localizations.localeOf(context).toString();
    final text = Theme.of(context).textTheme;
    final taken = [
      for (final event in events)
        if (event.skip == null) event,
    ];
    final skipped = [
      for (final event in events)
        if (event.skip != null) event,
    ];
    return Scaffold(
      appBar: pageBar(context, title: t.attachmentImportEventsTitle),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (taken.isNotEmpty)
                  FilledButton(
                    key: const ValueKey('events-import'),
                    onPressed: () => Navigator.of(context).pop(true),
                    child: ActionWords(
                      Icons.file_download_outlined,
                      Text(t.statementImport),
                    ),
                  ),
                OutlinedButton(
                  key: const ValueKey('events-cancel'),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: ActionWords(Icons.close, Text(t.cancel)),
                ),
              ],
            ),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: clearOfSystemBars(
                    context,
                    const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Text(
                          taken.isEmpty
                              ? t.attachmentImportNoEvents
                              : t.attachmentImportEventsBecome,
                          style: text.titleSmall,
                        ),
                      ),
                      SliverList.builder(
                        itemCount: taken.length,
                        itemBuilder: (_, i) => _taken(t, locale, taken[i]),
                      ),
                      if (skipped.isNotEmpty) ...[
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(
                              t.attachmentImportEventsSkipped,
                              style: text.titleSmall,
                            ),
                          ),
                        ),
                        SliverList.builder(
                          itemCount: skipped.length,
                          itemBuilder: (_, i) =>
                              _skipped(t, locale, skipped[i]),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// An event that becomes a Reminder: its title, when it happens, and
  /// that a time of a named zone is taken as it stands.
  Widget _taken(AppLocalizations t, String locale, CalendarFileEvent event) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(event.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (event.schedule case final schedule?)
              Text(scheduleText(t, locale, schedule)),
            if (event.zone case final zone?) Text(t.calendarEventZone(zone)),
          ],
        ),
      );

  /// An event left out: its title, else its day, over the reason.
  Widget _skipped(AppLocalizations t, String locale, CalendarFileEvent event) {
    final why = switch (event.skip) {
      CalendarSkip.cancelled => t.calendarSkipCancelled,
      CalendarSkip.noStart => t.calendarSkipNoStart,
      CalendarSkip.noTitle => t.calendarSkipNoTitle,
      CalendarSkip.repetition => t.calendarSkipRepetition,
      CalendarSkip.past => t.calendarSkipPast,
      CalendarSkip.already => t.calendarSkipAlready,
      null => '',
    };
    final name = switch (event.start) {
      _ when event.title.isNotEmpty => event.title,
      final start? => dayText(locale, start.day),
      null => null,
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(name ?? why),
      subtitle: name == null ? null : Text(why),
    );
  }
}
