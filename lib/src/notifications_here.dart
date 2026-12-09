import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// "Notifications on this phone" (obf-1261, ADR 0008): whether this
/// Device rings at all, as the desktop's "Notifications on this
/// computer". Off, [AlarmSync] arms nothing here; the Agenda still shows
/// everything. What became Missed while it was off stays out of the
/// Missed Summary ([withoutSilentTime]), so the times it was off are
/// kept beside it, a local setting never synced nor in a Backup.
const _offSpans = 'alertsOffSpans';

/// A time the switch was off: from when, until when; open while it is.
typedef _Span = ({DateTime from, DateTime? to});

/// Switches this Device's notifications [on] or off at the store's now,
/// keeping the time it was off. Times that ended before the Missed
/// Summary looks back ([alarmHorizonDays]) are let go.
void setNotificationsHere(Store store, bool on) {
  if (store.alertsOn == on) return;
  final now = store.clock().toUtc();
  final oldest = now.subtract(const Duration(days: alarmHorizonDays + 1));
  final spans = [
    for (final span in _spans(store))
      if (span.to?.isAfter(oldest) ?? true) span,
  ];
  if (on) {
    final open = spans.indexWhere((span) => span.to == null);
    if (open >= 0) spans[open] = (from: spans[open].from, to: now);
  } else {
    spans.add((from: now, to: null));
  }
  store.setLocalSetting(
    _offSpans,
    jsonEncode([
      for (final span in spans)
        [span.from.toIso8601String(), span.to?.toIso8601String()],
    ]),
  );
  store.alertsOn = on;
}

/// [summary] without what became Missed while this Device's
/// notifications were off; a Routine left with nothing goes.
MissedSummary withoutSilentTime(Store store, MissedSummary summary) {
  final spans = _spans(store);
  if (spans.isEmpty) return summary;
  bool silent(DateTime at) => spans.any(
    (span) => at.isAfter(span.from) && !(span.to?.isBefore(at) ?? false),
  );
  return MissedSummary(
    routines: [
      for (final routine in summary.routines)
        if ([
              for (final m in routine.missed)
                if (!silent(m.missedAt)) m,
            ]
            case final missed when missed.isNotEmpty)
          MissedRoutine(
            routine: routine.routine,
            note: routine.note,
            missed: missed,
          ),
    ],
    nextChange: summary.nextChange,
  );
}

/// The times kept; none when nothing readable is kept.
List<_Span> _spans(Store store) {
  final text = store.localSetting(_offSpans);
  if (text == null) return [];
  try {
    final raw = jsonDecode(text);
    if (raw is! List) return [];
    return [
      for (final item in raw)
        if (item case [final String from, final String? to])
          if (DateTime.tryParse(from) case final start?)
            if (to == null)
              (from: start.toUtc(), to: null)
            else if (DateTime.tryParse(to) case final end?)
              (from: start.toUtc(), to: end.toUtc()),
    ];
  } on FormatException {
    return [];
  }
}
