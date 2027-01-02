import 'dart:convert';

import 'ai_task.dart';
import 'entry.dart';
import 'notes.dart';
import 'pending.dart';
import 'store.dart';

/// One change of Ask as the chat shows it (obf-1418, ADR 0095): what one
/// tool call drafted, or several that drafted on the same entity.
class AskChange {
  /// The tool calls it is of, by the ids [AskJudged.noteAskCall] gave
  /// them, the oldest first; empty for what waits without any.
  final List<String> calls;

  /// The entities it drafts on.
  final Set<String> entities;

  /// What it changes, by entity and kind, as [AiTask.aiReview] has it.
  final List<AiReviewItem> items;

  const AskChange(this.calls, this.entities, this.items);
}

/// Ask's changes judged one by one (obf-1418, ADR 0095). They stay drafts
/// of the one AI Task (ADR 0022); which of them are Ask's, and which call
/// made them, is a local setting, by id only. The twin of the desktop
/// core's `ask_judged.rs`.
extension AskJudged on Store {
  /// The local setting that holds the tool calls whose drafts wait: a JSON
  /// list, the oldest first, of `{"entities":[…],"id":…}`.
  static const askCallsKey = 'askChanges';

  /// The tool calls kept; none for a broken setting.
  List<(String, List<String>)> _calls() {
    final Object? json;
    try {
      json = jsonDecode(localSetting(askCallsKey) ?? '[]');
    } on FormatException {
      return const [];
    }
    if (json is! List) return const [];
    return [
      for (final call in json)
        if (call case {
          'id': final String id,
          'entities': final List<Object?> on,
        })
          (id, on.whereType<String>().toList()),
    ];
  }

  void _keepCalls(List<(String, List<String>)> calls) {
    if (calls.isEmpty) return removeLocalSetting(askCallsKey);
    setLocalSetting(
      askCallsKey,
      jsonEncode(
        sortedJson([
          for (final (id, entities) in calls) {'id': id, 'entities': entities},
        ]),
      ),
    );
  }

  /// Keeps that one tool call of Ask drafted on [entities]; nothing for a
  /// call that drafted nothing.
  void noteAskCall(Iterable<String> entities) {
    final on = {...entities}.toList();
    if (on.isEmpty) return;
    _keepCalls([..._calls(), (Store.newId(), on)]);
  }

  /// The ids of the tool calls whose drafts wait, the oldest first. What a
  /// question adds to them is what its answer names.
  List<String> askCallIds() => [for (final (id, _) in _calls()) id];

  /// Ask's changes that wait, the oldest first by their last tool call.
  /// Tool calls that drafted on the same entity are one. What waits
  /// without a tool call, drafted before there were any kept, comes first
  /// as one change without [AskChange.calls]: the phone has no AI port, so
  /// it is Ask's too.
  List<AskChange> askChanges() {
    final task = aiTask;
    final set = task == null ? null : pendingSet(task);
    if (task == null || set == null) return const [];
    final drafted = {for (final d in set.drafts) d.entity};
    final groups = <(List<String>, Set<String>)>[];
    for (final (id, on) in _calls()) {
      final entities = on.where(drafted.contains).toSet();
      if (entities.isEmpty) continue;
      final calls = <String>[];
      groups.removeWhere((group) {
        if (!group.$2.any(entities.contains)) return false;
        calls.addAll(group.$1);
        entities.addAll(group.$2);
        return true;
      });
      groups.add((calls..add(id), entities));
    }
    final claimed = {for (final (_, entities) in groups) ...entities};
    final rest = drafted.difference(claimed);
    if (rest.isNotEmpty) groups.insert(0, (const [], rest));
    final items = [for (final (_, held) in aiReview(task)) ...held];
    return [
      for (final (calls, entities) in groups)
        if ([
              for (final item in items)
                if (entities.contains(item.entity)) item,
            ]
            case final held when held.isNotEmpty)
          AskChange(calls, entities, held),
    ];
  }

  /// [chosen] with every other waiting change they cannot be kept without:
  /// one that makes an entity they name, or that moves something away from
  /// what they delete.
  List<AskChange> neededBy(List<AskChange> chosen) =>
      _reach(chosen, (from, to) => _needs(from, to));

  /// [chosen] with every other waiting change that cannot be kept without
  /// them.
  List<AskChange> needing(List<AskChange> chosen) =>
      _reach(chosen, (from, to) => _needs(to, from));

  List<AskChange> _reach(
    List<AskChange> chosen,
    bool Function(AskChange from, AskChange to) takes,
  ) {
    final all = askChanges();
    bool among(List<AskChange> list, AskChange c) =>
        list.any((l) => l.entities.any(c.entities.contains));
    final out = [
      for (final c in all)
        if (among(chosen, c)) c,
    ];
    for (var i = 0; i < out.length; i++) {
      for (final c in all) {
        if (!among(out, c) && takes(out[i], c)) out.add(c);
      }
    }
    return [
      for (final c in all)
        if (among(out, c)) c,
    ];
  }

  /// Whether [change] cannot be kept without [other].
  bool _needs(AskChange change, AskChange other) {
    final made = {
      for (final entity in other.entities)
        if (loggedHistory(entity).isEmpty) entity,
    };
    final gone = {
      for (final item in change.items)
        for (final c in item.changes)
          if (c.field == NoteKeys.type && c.after == null) item.entity,
    };
    return change.items.any(
          (item) => made.any(
            (id) =>
                item.entity.contains(id) ||
                item.changes.any(
                  (c) => c.field.contains(id) || (c.after ?? '').contains(id),
                ),
          ),
        ) ||
        other.items.any(
          (item) => item.changes.any(
            (c) => gone.any((id) => (c.before ?? '').contains(id)),
          ),
        );
  }

  /// Accepts [chosen], and what they need ([neededBy]): their drafts are
  /// written as at [PendingChanges.acceptPending], the others wait on.
  void acceptAskChanges(List<AskChange> chosen) {
    final task = aiTask;
    if (task == null) return;
    final on = {for (final c in neededBy(chosen)) ...c.entities};
    if (on.isEmpty) return;
    acceptPending(task, only: (d) => on.contains(d.entity));
    _dropDecided();
  }

  /// Rejects [chosen], and what needs them ([needing]): their drafts are
  /// gone, the others wait on.
  void rejectAskChanges(List<AskChange> chosen) {
    final task = aiTask;
    if (task == null) return;
    final on = {for (final c in needing(chosen)) ...c.entities};
    if (on.isEmpty) return;
    declineDrafts(task, (d) => on.contains(d.entity));
    _dropDecided();
  }

  /// Leaves out of the setting every tool call none of whose drafts waits.
  void _dropDecided() {
    final task = aiTask;
    final drafted = {
      for (final d
          in (task == null ? null : pendingSet(task))?.drafts ??
              const <PendingDraft>[])
        d.entity,
    };
    final calls = _calls();
    final left = [
      for (final call in calls)
        if (call.$2.any(drafted.contains)) call,
    ];
    if (left.length != calls.length) _keepCalls(left);
  }
}
