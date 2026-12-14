import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_lock.dart';
import 'covered_text.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'system_bars.dart';

/// The review of what the phone's Ask changed (obf-1288), from the line
/// "Changes by Ask wait for your review" on the Ask page: the changes of
/// its AI Task grouped by kind ([Store.aiReview]), each with the Note,
/// Area, Topic or Routine it changes and what each field was and becomes,
/// a password and a one-time code covered; Accept keeps them all and
/// Reject none. Nothing of it is in the log, nor shown anywhere else on
/// the phone, before Accept. What lies in a locked Area while it is
/// closed is named by its Area being locked only.
class AskReviewScreen extends StatelessWidget {
  final Store store;

  /// The AI Task's pending set.
  final String task;

  const AskReviewScreen({super.key, required this.store, required this.task});

  /// The fields a review leaves out: written with what it names, or of
  /// no meaning to the user.
  static const _unshown = {
    NoteKeys.type,
    NoteKeys.captured,
    NoteKeys.spawned,
    NoteKeys.nudge,
    NoteKeys.language,
    SectionKeys.note,
    ChecklistKeys.made,
    ChecklistKeys.order,
    ChecklistKeys.indent,
    RoutineKeys.trashedWith,
    RoutineKeys.birthday,
  };

  static String _kindLabel(AppLocalizations t, AiChangeKind kind) =>
      switch (kind) {
        AiChangeKind.noteAdded => t.phoneAskKindNoteAdded,
        AiChangeKind.noteFiled => t.phoneAskKindNoteFiled,
        AiChangeKind.noteMerged => t.phoneAskKindNoteMerged,
        AiChangeKind.noteTrashed => t.phoneAskKindNoteTrashed,
        AiChangeKind.noteRestored => t.phoneAskKindNoteRestored,
        AiChangeKind.noteText => t.phoneAskKindNoteText,
        AiChangeKind.noteImportance => t.phoneAskKindNoteImportance,
        AiChangeKind.list => t.phoneAskKindList,
        AiChangeKind.login => t.phoneAskKindLogin,
        AiChangeKind.frog => t.phoneAskKindFrog,
        AiChangeKind.routine => t.phoneAskKindRoutine,
        AiChangeKind.place => t.phoneAskKindPlace,
        AiChangeKind.other => t.phoneAskKindOther,
      };

  static String _fieldLabel(AppLocalizations t, String field) =>
      switch (field) {
        NoteKeys.text => t.text,
        NoteKeys.place => t.phoneAskFieldPlace,
        NoteKeys.merged => t.phoneAskFieldMerged,
        NoteKeys.importance => t.importance,
        NoteKeys.trashed => t.trashTitle,
        ChecklistKeys.kind => t.badgeKind,
        LoginKeys.username => t.loginUsername,
        LoginKeys.password => t.loginPassword,
        LoginKeys.addresses => t.loginAddresses,
        LoginKeys.oneTimeCode => t.loginOneTimeCode,
        PlaceKeys.name => t.kindName,
        PlaceKeys.colour => t.colourHeading,
        PlaceKeys.icon => t.iconHeading,
        PlaceKeys.area => t.phoneAskFieldPlace,
        RoutineKeys.start ||
        RoutineKeys.times ||
        RoutineKeys.rule => t.sessionSchedule,
        RoutineKeys.renag => t.renagHeading,
        RoutineKeys.escalation => t.escalationHeading,
        RoutineKeys.sound => t.ringSound,
        HeadsUpKeys.headsUps => t.headsUpsHeading,
        StarKeys.starred => t.favourite,
        _ => field,
      };

  /// The title of the Note [id], or of the Area or Topic: as the task
  /// drafts its text or name, else as the log has it.
  String _title(PendingSet? set, String id) {
    String? drafted(String field) {
      String? value;
      for (final d in set?.drafts ?? const <PendingDraft>[]) {
        if (d.entity == id && d.field == field) value = d.value;
      }
      return value;
    }

    if (id.startsWith('note:')) {
      final text = drafted(NoteKeys.text);
      final shown = text != null
          ? StoredText.read(text).text
          : switch (Notes(store).byId(id)) {
              final note? => coveredName(note),
              null => '',
            };
      final line = shown.split('\n').first.trim();
      return line.isEmpty ? id : line;
    }
    final places = Places(store);
    return drafted(PlaceKeys.name) ??
        places.areaById(id)?.name ??
        places.topicById(id)?.name ??
        id;
  }

  /// Whether [note] lies in a locked Area that is closed now.
  bool _closed(AppLock? lock, String? note) {
    if (lock == null || note == null) return false;
    final places = Places(store);
    final place = Notes(store).byId(note)?.place;
    if (place == null) return false;
    return lock.isAreaClosed(places.topicById(place)?.areaId ?? place);
  }

  /// [value] of [field] as the review shows it.
  String _value(AppLocalizations t, PendingSet? set, String field, String? v) {
    if (v == null) return t.phoneAskReviewRemoved;
    return switch (field) {
      // Covered, as a Login's History shows them.
      LoginKeys.password || LoginKeys.oneTimeCode => '••••••',
      NoteKeys.text => StoredText.read(v).text,
      NoteKeys.place || NoteKeys.merged || PlaceKeys.area => _title(set, v),
      NoteKeys.trashed => t.trashTitle,
      NoteKeys.importance => switch (v) {
        'unimportant' => t.importanceUnimportant,
        'important' => t.importanceImportant,
        _ => t.importanceNormal,
      },
      ChecklistKeys.kind when v.startsWith('${LoginKeys.login}:') =>
        t.kindLogin,
      _ => v,
    };
  }

  void _accept(BuildContext context) {
    store.acceptPending(task);
    AnnouncementsScope.of(context)?.announce(context.t.phoneAskAccepted);
    Navigator.of(context).pop();
  }

  void _reject(BuildContext context) {
    store.declinePending(task);
    AnnouncementsScope.of(context)?.announce(context.t.phoneAskRejected);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final lock = LockScope.of(context);
    final set = store.pendingSet(task);
    final review = store.aiReview(task);
    Widget change(AiFieldChange c) {
      final before = c.before;
      final after = _value(t, set, c.field, c.after);
      final String line;
      if (c.field == StarKeys.starred) {
        line = c.after == null ? t.removeFromFavourites : t.addToFavourites;
      } else {
        final label = _fieldLabel(t, c.field);
        line = before == null
            ? '$label: $after'
            : '$label: ${t.phoneAskReviewWas(after, _value(t, set, c.field, before))}';
      }
      return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(line, maxLines: 4, overflow: TextOverflow.ellipsis),
      );
    }

    return Scaffold(
      appBar: pageBar(context, title: t.phoneAskReviewTitle),
      body: ListView(
        key: const ValueKey('ask-review-list'),
        padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
        children: [
          Text(t.phoneAskReviewIntro, style: weak),
          if (review.isEmpty) ...[
            const SizedBox(height: 16),
            Text(t.phoneAskReviewNone),
          ],
          for (final (kind, items) in review) ...[
            const SizedBox(height: 16),
            Text(_kindLabel(t, kind), style: sectionHeading(context)),
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _closed(lock, item.note)
                    ? Text(t.phoneAskReviewLocked, style: weak)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _title(set, item.note ?? item.entity),
                            style: theme.textTheme.titleSmall,
                          ),
                          for (final c in item.changes)
                            if (!_unshown.contains(c.field)) change(c),
                        ],
                      ),
              ),
          ],
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('ask-review-accept'),
                  onPressed: review.isEmpty ? null : () => _accept(context),
                  icon: const Icon(Icons.check),
                  label: Text(t.phoneAskReviewAccept),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('ask-review-reject'),
                  onPressed: () => _reject(context),
                  icon: const Icon(Icons.close),
                  label: Text(t.phoneAskReviewReject),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
