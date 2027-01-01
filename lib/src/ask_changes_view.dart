import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_lock.dart';
import 'area_look.dart';
import 'covered_text.dart';
import 'l10n.dart';
import 'pictograms.dart';
import 'place_names.dart';
import 'ring_sounds.dart';
import 'schedule_text.dart';
import 'side_by_side.dart';
import 'spotlight.dart';
import 'text_diff.dart';

/// One thing a change of Ask sets: its label, null for a text, and what it
/// was and becomes in words, null for nothing.
typedef _Part = ({String? label, String? before, String? after});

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
      // By the names the picker gives them (obf-1424, obf-1425); an emoji
      // is its own.
      PlaceKeys.icon when areaIcons.contains(v) => t.iconName(v),
      PlaceKeys.colour when areaPalette.contains(v) => t.areaColourName('c$v'),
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
  _Part _schedule(AppLocalizations t, AiReviewItem item) {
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
    String? said(Map<String, String?> values) =>
        switch (Routines.scheduleOf(values)) {
          final schedule? => scheduleText(t, locale, schedule),
          null => null,
        };
    return (label: t.sessionSchedule, before: said(before), after: said(after));
  }

  /// What [item] changes: a text whole and without a label, any other value
  /// as what it was and what it becomes.
  List<_Part> _parts(AppLocalizations t, PendingSet? set, AiReviewItem item) {
    final out = <_Part>[];
    var scheduled = false;
    for (final c in item.changes) {
      if (_unshown.contains(c.field)) continue;
      if (RoutineKeys.scheduleFields.contains(c.field)) {
        if (!scheduled) out.add(_schedule(t, item));
        scheduled = true;
        continue;
      }
      if (c.field == StarKeys.starred) {
        out.add((
          label: null,
          before: c.after == null ? t.favourite : null,
          after: c.after == null ? null : t.favourite,
        ));
        continue;
      }
      String? said(String? v) => v == null ? null : _value(t, set, c.field, v);
      out.add((
        label: c.field == NoteKeys.text ? null : _fieldLabel(t, c.field),
        before: said(c.before),
        after: said(c.after),
      ));
    }
    return out;
  }

  /// The lines of [parts] as one patch: a text line by line, any other
  /// value behind its label.
  static List<DiffLine> _lines(List<_Part> parts) {
    final out = <DiffLine>[];
    for (final (:label, :before, :after) in parts) {
      if (label == null && before != null && after != null) {
        out.addAll(unifiedDiff(before, after));
        continue;
      }
      List<List<DiffWord>> rows(String? value) => [
        if (value != null)
          if (label != null)
            [('$label: $value', false)]
          else
            for (final line in value.split('\n')) [(line, false)],
      ];
      out
        ..addAll(rows(before).map(DiffRemoved.new))
        ..addAll(rows(after).map(DiffAdded.new));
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
    final (removed: red, added: green) = diffTints(scheme);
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
    final parts = _parts(t, set, item);
    final lines = _lines(parts);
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
          Wrap(
            spacing: 8,
            children: [
              if (cut)
                TextButton(
                  key: ValueKey('ask-show-all-${item.entity}'),
                  onPressed: () => setState(() => _whole.add(id)),
                  child: ActionWords(
                    Icons.expand_more,
                    Text(t.phoneAskShowAll(more)),
                  ),
                ),
              // Only where there are two versions (obf-1421).
              if (parts.any((p) => p.before != null && p.after != null))
                Spotlight(
                  id: 'ask-side-by-side',
                  child: SideBySideButton(
                    key: ValueKey('side-by-side-${item.entity}'),
                    parts: () => [
                      for (final (:label, :before, :after) in parts)
                        SidePart(
                          label: label,
                          leftTitle: t.noteHistoryBefore,
                          rightTitle: t.noteHistoryAfter,
                          left: before,
                          right: after,
                        ),
                    ],
                  ),
                ),
            ],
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
              icon: besideWords(context, const Icon(Icons.check)),
              label: ActionWords(Icons.check, Text(t.phoneAskReviewAccept)),
            ),
            OutlinedButton.icon(
              key: ValueKey('ask-reject-$name'),
              onPressed: widget.enabled
                  ? () => _decide(chosen, accept: false)
                  : null,
              icon: besideWords(context, const Icon(Icons.close)),
              label: ActionWords(Icons.close, Text(t.phoneAskReviewReject)),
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
                  icon: besideWords(
                    context,
                    Icon(_inspects ? Icons.expand_less : Icons.expand_more),
                  ),
                  label: ActionWords(
                    _inspects ? Icons.expand_less : Icons.expand_more,
                    Text(
                      _inspects ? t.phoneAskInspectClose : t.phoneAskInspect,
                    ),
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
