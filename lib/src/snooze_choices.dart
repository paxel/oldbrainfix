import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';

/// How a Snooze choice of [minutes] reads: "10 min", "2 h".
String snoozeLabel(AppLocalizations t, int minutes) =>
    minutes < 60 || minutes % 60 != 0
    ? t.renagMinutes(minutes)
    : t.snoozeHours(minutes ~/ 60);

/// The three Snooze choices of [level], with how each reads.
List<(int, String)> snoozeChoices(AppLocalizations t, SnoozeLevel level) => [
  for (final m in level.minutes) (m, snoozeLabel(t, m)),
];
