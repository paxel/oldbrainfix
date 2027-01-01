import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'announcements.dart';
import 'crash_guard.dart';
import 'l10n.dart';
import 'pictograms.dart';

/// Mails a problem report with [body] to the developer; the user still
/// sends or discards the mail.
Future<void> mailProblemReport(String body) => mailCrashReport(
  '${crashReportHeader()}\n\n$body',
  subject: 'Old Brain Fix problem report',
);

/// What tapping a failure's announcement opens (UI laws,
/// "Announcements"): the [cause] and the [fix], one sentence each, the
/// full [details] text, Close and Report. Report hands the details to
/// [report].
Future<void> showFailure(
  BuildContext context, {
  required String title,
  required String cause,
  required String fix,
  required String details,
  Future<void> Function(String body) report = mailProblemReport,
}) => showDialog<void>(
  context: context,
  builder: (context) {
    final t = context.t;
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$cause $fix'),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                details,
                key: const ValueKey('failureDetails'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.close)),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            unawaited(report(details));
          },
          child: ActionWords(Icons.bug_report_outlined, Text(t.report)),
        ),
      ],
    );
  },
);

/// Announces at the top that a job failed, in [text], which carries no
/// values; its tap opens [showFailure] with the [title], [cause], [fix]
/// and [details]. The navigator is taken now, so the tap still works
/// once the page it came from has closed.
void announceFailure(
  BuildContext context,
  String text, {
  required String title,
  required String cause,
  required String fix,
  required String details,
}) => announceFailureWith(
  AnnouncementsScope.of(context),
  Navigator.of(context, rootNavigator: true),
  text,
  title: title,
  cause: cause,
  fix: fix,
  details: details,
);

/// [announceFailure] with the [announcements] and the [navigator] taken
/// before an await.
void announceFailureWith(
  Announcements? announcements,
  NavigatorState navigator,
  String text, {
  required String title,
  required String cause,
  required String fix,
  required String details,
}) {
  if (announcements == null) return;
  announcements.announce(
    text,
    onTap: () => unawaited(
      showFailure(
        navigator.context,
        title: title,
        cause: cause,
        fix: fix,
        details: details,
      ),
    ),
  );
}

/// Announces at the top that a job finished, in [text], which carries
/// no values; its tap opens [details] under [text], and Close. The
/// navigator is taken now, so the tap still works once the page it came
/// from has closed.
void announceDone(BuildContext context, String text, String details) =>
    announceDoneWith(
      AnnouncementsScope.of(context),
      Navigator.of(context, rootNavigator: true),
      text,
      details,
    );

/// [announceDone] with the [announcements] and the [navigator] taken
/// before an await.
void announceDoneWith(
  Announcements? announcements,
  NavigatorState navigator,
  String text,
  String details,
) => announcements?.announce(
  text,
  onTap: () => unawaited(
    showDialog<void>(
      context: navigator.context,
      builder: (context) => AlertDialog(
        title: Text(text),
        content: Text(details),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: ActionWords(Icons.close, Text(context.t.close)),
          ),
        ],
      ),
    ),
  ),
);
