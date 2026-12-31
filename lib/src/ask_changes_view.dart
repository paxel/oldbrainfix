import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_lock.dart';
import 'covered_text.dart';
import 'l10n.dart';
import 'place_names.dart';
import 'ring_sounds.dart';
import 'schedule_text.dart';
import 'text_diff.dart';

/// Changes of Ask in its chat (obf-1418, ADR 0095): how many there are,
/// with Accept, Reject and Inspect for all of them. Inspect opens them
/// here as a patch, each with its own Accept and Reject, a long one cut to
/// a few lines until "Show all". Nothing of them is in the log, nor shown
/// anywhere else on the phone, before Accept. A password and a one-time
/// code are covered, and what lies in a locked Area while it is closed is
/// named by its Area being locked only.
class AskChangesView extends StatefulWidget {
  final Store store;

  /// The changes shown, never empty.
  final List<AskChange> changes;

  /// Tells this block's keys from the others' of the page.
  final String name;

  /// Whether they may be decided now: not while a question runs.
  final bool enabled;

  /// Called once some were accepted or rejected.
  final VoidCallback onDecided;

  const AskChangesView({
    super.key,
    required this.store,
    required this.changes,
    required this.name,
    required this.enabled,
    required this.onDecided,
  });

  @override
  State<AskChangesView> createState() => _AskChangesViewState();
}

class _AskChangesViewState extends State<AskChangesView> {
  /// How many lines of a change are shown before "Show all".
  static const _few = 6;

  bool _inspects = false;

  /// The items shown whole, by entity and kind.
  final _whole = <(String, AiChangeKind)>{};

  Store get store => widget.store;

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
        RoutineKeys.renag => t.renagHeading,
        RoutineKeys.escalation => t.escalationHeading,
        RoutineKeys.sound => t.ringSound,
        HeadsUpKeys.headsUps => t.headsUpsHeading,
        StarKeys.starred => t.favourite,
        _ => field,
      };

  /// The title of the Note [id], or of the Area or Topic: as the task
  /// drafts its text or name, else as the log has it.
  String _title(AppLocalizations t, PendingSet? set, String id) {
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
    if (drafted(PlaceKeys.name) case final name?) return name;
    if (places.areaById(id) case final area?) return areaName(t, area);
    if (places.topicById(id) case final topic?) return topicName(t, topic);
    return id;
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
  String _value(AppLocalizations t, PendingSet? set, String field, String v) {
    return switch (field) {
      // Covered, as a Login's History shows them.
      LoginKeys.password || LoginKeys.oneTimeCode => '••••••',
      NoteKeys.text => StoredText.read(v).text,
      NoteKeys.place || NoteKeys.merged || PlaceKeys.area => _title(t, set, v),
      NoteKeys.trashed => t.trashTitle,
      NoteKeys.importance => switch (v) {
        'unimportant' => t.importanceUnimportant,
        'important' => t.importanceImportant,
        _ => t.importanceNormal,
      },
      RoutineKeys.renag => switch (int.tryParse(v)) {
        final minutes? => t.renagMinutes(minutes),
        null => v,
      },
      RoutineKeys.sound => shippedSoundName(t, v),
      ChecklistKeys.kind when v.startsWith('${LoginKeys.login}:') =>
        t.kindLogin,
      _ => v,
    };
  }

  /// What stands in a list of names for [change].
  String _name(
    AppLocalizations t,
    AppLock? lock,
    PendingSet? set,
    AskChange change,
  ) {
    final item = change.items.first;
    return _closed(lock, item.note)
        ? t.phoneAskReviewLocked
        : _title(t, set, item.note ?? item.entity);
  }

  void _decide(List<AskChange> chosen, {required bool accept}) {
    if (accept) {
      store.acceptAskChanges(chosen);
    } else {
      store.rejectAskChanges(chosen);
    }
    AnnouncementsScope.of(context)?.announce(
      accept ? context.t.phoneAskAccepted : context.t.phoneAskRejected,
    );
    widget.onDecided();
  }

  /// The schedule of the Routine [item] is of, before and after, in
  /// words; its fields only mean something together.
  List<DiffLine> _schedule(AppLocalizations t, AiReviewItem item) {
    final locale = Localizations.localeOf(context).toString();
    final before = {
      for (final field in RoutineKeys.scheduleFields)
        field: store.current(item.entity, field),
    };
    final after = {
      ...before,
      for (final c in item.changes)
        if (before.containsKey(c.field)) c.field: c.after,
    };
    List<DiffWord>? row(Map<String, String?> values) =>
        switch (Routines.scheduleOf(values)) {
          final schedule? => [
            (
              '${t.sessionSchedule}: ${scheduleText(t, locale, schedule)}',
              false,
            ),
          ],
          null => null,
        };
    return [
      if (row(before) case final words?) DiffRemoved(words),
      if (row(after) case final words?) DiffAdded(words),
    ];
  }

  /// The lines of [item]'s patch: a text line by line, any other value as
  /// what it was and what it becomes.
  List<DiffLine> _lines(
    AppLocalizations t,
    PendingSet? set,
    AiReviewItem item,
  ) {
    final out = <DiffLine>[];
    var scheduled = false;
    for (final c in item.changes) {
      if (_unshown.contains(c.field)) continue;
      if (RoutineKeys.scheduleFields.contains(c.field)) {
        if (scheduled) continue;
        scheduled = true;
        out.addAll(_schedule(t, item));
        continue;
      }
      final before = c.before;
      final after = c.after;
      if (c.field == NoteKeys.text) {
        String text(String? v) => v == null ? '' : StoredText.read(v).text;
        if (before == null) {
          out.addAll([
            for (final line in text(after).split('\n'))
              DiffAdded([(line, false)]),
          ]);
        } else if (after == null) {
          out.addAll([
            for (final line in text(before).split('\n'))
              DiffRemoved([(line, false)]),
          ]);
        } else {
          out.addAll(unifiedDiff(text(before), text(after)));
        }
        continue;
      }
      if (c.field == StarKeys.starred) {
        final star = [(t.favourite, false)];
        out.add(after == null ? DiffRemoved(star) : DiffAdded(star));
        continue;
      }
      final label = _fieldLabel(t, c.field);
      List<DiffWord> row(String value) => [
        ('$label: ${_value(t, set, c.field, value)}', false),
      ];
      if (before != null) out.add(DiffRemoved(row(before)));
      if (after != null) out.add(DiffAdded(row(after)));
    }
    return out;
  }

  /// [lines] as a patch: removed ones on red, added ones on green, never
  /// wrapped; it scrolls left and right.
  Widget _patch(AppLocalizations t, List<DiffLine> lines) {
    final scheme = Theme.of(context).colorScheme;
    final style = TextStyle(
      fontFamily: 'monospace',
      fontSize: 13,
      color: scheme.onSurface,
    );
    final weak = style.copyWith(color: scheme.onSurfaceVariant);
    final dark = scheme.brightness == Brightness.dark;
    final red = dark ? const Color(0xFFFF6B6B) : const Color(0xFFC62828);
    final green = dark ? const Color(0xFF5CD67B) : const Color(0xFF2E7D32);
    Widget changed(String sign, List<DiffWord> words, Color tint) => ColoredBox(
      color: tint.withValues(alpha: 0.14),
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: '$sign '),
            for (final (word, mark) in words)
              TextSpan(
                text: word,
                style: mark
                    ? TextStyle(backgroundColor: tint.withValues(alpha: 0.3))
                    : null,
              ),
          ],
        ),
        softWrap: false,
      ),
    );
    return LayoutBuilder(
      builder: (context, room) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: room.maxWidth),
          child: IntrinsicWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final line in lines)
                  switch (line) {
                    DiffSame(:final text) => Text(
                      '  $text',
                      style: weak,
                      softWrap: false,
                    ),
                    DiffRemoved(:final words) => changed('−', words, red),
                    DiffAdded(:final words) => changed('+', words, green),
                    DiffFold(:final lines) => Text(
                      t.phoneAskFolded(lines),
                      style: weak,
                      softWrap: false,
                    ),
                  },
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(
    AppLocalizations t,
    AppLock? lock,
    PendingSet? set,
    AiReviewItem item,
  ) {
    final theme = Theme.of(context);
    final weak = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (_closed(lock, item.note)) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(t.phoneAskReviewLocked, style: weak),
      );
    }
    final id = (item.entity, item.kind);
    final lines = _lines(t, set, item);
    final more = lines.length - _few;
    final cut = more > 1 && !_whole.contains(id);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_kindLabel(t, item.kind), style: weak),
          Text(
            _title(t, set, item.note ?? item.entity),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          _patch(t, cut ? lines.sublist(0, _few) : lines),
          if (cut)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: ValueKey('ask-show-all-${item.entity}'),
                onPressed: () => setState(() => _whole.add(id)),
                child: Text(t.phoneAskShowAll(more)),
              ),
            ),
          if (item.changes.any((c) => c.mineWins))
            Text(t.phoneAskEditStays, style: weak),
        ],
      ),
    );
  }

  /// Accept and Reject of [chosen], and under them what else goes along.
  Widget _buttons(
    AppLocalizations t,
    AppLock? lock,
    PendingSet? set,
    List<AskChange> chosen, {
    required String name,
    List<Widget> more = const [],
  }) {
    final theme = Theme.of(context);
    String others(List<AskChange> all) => {
      for (final c in all)
        if (!chosen.any((s) => s.entities.any(c.entities.contains)))
          _name(t, lock, set, c),
    }.join(', ');
    final keeps = others(store.neededBy(chosen));
    final drops = others(store.needing(chosen));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton.icon(
              key: ValueKey('ask-accept-$name'),
              onPressed: widget.enabled
                  ? () => _decide(chosen, accept: true)
                  : null,
              icon: const Icon(Icons.check),
              label: Text(t.phoneAskReviewAccept),
            ),
            OutlinedButton.icon(
              key: ValueKey('ask-reject-$name'),
              onPressed: widget.enabled
                  ? () => _decide(chosen, accept: false)
                  : null,
              icon: const Icon(Icons.close),
              label: Text(t.phoneAskReviewReject),
            ),
            ...more,
          ],
        ),
        if (keeps.isNotEmpty)
          Text(t.phoneAskAlsoAccepts(keeps), style: theme.textTheme.bodySmall),
        if (drops.isNotEmpty)
          Text(t.phoneAskAlsoRejects(drops), style: theme.textTheme.bodySmall),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final lock = LockScope.of(context);
    final task = store.aiTask;
    final set = task == null ? null : store.pendingSet(task);
    final changes = widget.changes;
    final name = widget.name;
    return Card(
      key: ValueKey('ask-changed-$name'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t.phoneAskChanged(changes.length),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            _buttons(
              t,
              lock,
              set,
              changes,
              name: name,
              more: [
                TextButton.icon(
                  key: ValueKey('ask-inspect-$name'),
                  onPressed: () => setState(() => _inspects = !_inspects),
                  icon: Icon(_inspects ? Icons.expand_less : Icons.expand_more),
                  label: Text(
                    _inspects ? t.phoneAskInspectClose : t.phoneAskInspect,
                  ),
                ),
              ],
            ),
            if (_inspects)
              for (final (i, change) in changes.indexed) ...[
                const Divider(height: 24),
                for (final item in change.items) _item(t, lock, set, item),
                if (changes.length > 1) ...[
                  const SizedBox(height: 8),
                  _buttons(t, lock, set, [change], name: '$name-$i'),
                ],
              ],
          ],
        ),
      ),
    );
  }
}
