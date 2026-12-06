import 'dart:convert';
import 'dart:math';

import 'ask.dart';
import 'hidden_from_ai.dart';
import 'notes.dart';
import 'store.dart';

/// One question of Ask's thread as this Device keeps it (obf-1228, ADR
/// 0051): the question, its answer, the provider and model that gave it,
/// which Report answer names, and the Notes it was kept as and added to
/// last, by id. The provider's address and key are never kept with it.
class AskThreadEntry {
  final String question;
  final AskAnswer answer;

  /// The provider's name, as the page shows it.
  final String provider;
  final String model;

  /// The Note it was kept as.
  final String? kept;

  /// The Note it was added to last with Add to Note… (#316).
  final String? added;

  const AskThreadEntry({
    required this.question,
    required this.answer,
    required this.provider,
    required this.model,
    this.kept,
    this.added,
  });

  /// It as the local setting holds it.
  Map<String, Object> toJson() => {
    'question': question,
    'answer': answer.text,
    'notes': answer.notes,
    'read': answer.read,
    'cut': answer.cut,
    'unchecked': answer.unchecked,
    'provider': provider,
    'model': model,
    'kept': ?kept,
    'added': ?added,
  };

  /// The entry in [json], as [toJson] writes it; null for anything
  /// without a question and an answer.
  static AskThreadEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final question = json['question'];
    final text = json['answer'];
    if (question is! String || text is! String) return null;
    List<String> ids(Object? list) =>
        list is List ? list.whereType<String>().toList() : const [];
    String? id(Object? value) => value is String ? value : null;
    return AskThreadEntry(
      question: question,
      answer: AskAnswer(
        text: text,
        notes: ids(json['notes']),
        read: ids(json['read']),
        cut: json['cut'] == true,
        unchecked: json['unchecked'] == true,
      ),
      provider: id(json['provider']) ?? '',
      model: id(json['model']) ?? '',
      kept: id(json['kept']),
      added: id(json['added']),
    );
  }
}

/// Ask's thread on this Device (obf-1228, ADR 0051): kept until Start
/// over, through leaving the page and a restart, as a local setting, so
/// never synced, never in the log and in no Backup; and the questions
/// asked on it, kept the same way (obf-1231).
extension AskThread on Store {
  /// The local setting that holds the thread, as a JSON list of
  /// [AskThreadEntry.toJson], the oldest first.
  static const askThreadKey = 'askThread';

  /// The thread kept, the oldest first, with the Notes now Hidden from AI
  /// or no longer on this Device left out of it: their ids, and their
  /// links in the answers, which keep their words. What is left out is
  /// kept so. A broken setting holds no thread.
  List<AskThreadEntry> askThread() {
    final raw = localSetting(askThreadKey);
    if (raw == null) return const [];
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (json is! List) return const [];
    final kept = [for (final item in json) ?AskThreadEntry.fromJson(item)];
    final named = {
      for (final entry in kept) ...[
        ...entry.answer.notes,
        ...entry.answer.read,
        ?entry.kept,
        ?entry.added,
      ],
    };
    final notes = Notes(this);
    final gone = {
      for (final id in named)
        if (notes.byId(id) == null) id,
      ...hiddenFromAiAmong(named),
    };
    if (gone.isEmpty) return kept;
    final out = [for (final entry in kept) _without(entry, gone)];
    keepAskThread(out);
    return out;
  }

  /// Keeps [thread], the oldest first; an empty one is none.
  void keepAskThread(List<AskThreadEntry> thread) {
    if (thread.isEmpty) return dropAskThread();
    setLocalSetting(
      askThreadKey,
      jsonEncode([for (final entry in thread) entry.toJson()]),
    );
  }

  /// Start over: the thread is gone.
  void dropAskThread() => removeLocalSetting(askThreadKey);

  /// The local setting that holds the questions asked on this Device
  /// (obf-1231), as a JSON list of strings, the oldest first.
  static const askHistoryKey = 'askHistory';

  /// How many questions [askHistory] keeps.
  static const askHistoryKept = 100;

  /// The last [askHistoryKept] questions asked on this Device, the oldest
  /// first, which Up and Down in the question field step through
  /// (obf-1231). Start over leaves them. A broken setting holds none.
  List<String> askHistory() {
    try {
      if (jsonDecode(localSetting(askHistoryKey) ?? '[]')
          case final List<Object?> questions) {
        return questions.whereType<String>().toList();
      }
    } on FormatException {
      // A broken setting holds none.
    }
    return [];
  }

  /// Keeps [question], asked now, as the newest of [askHistory], the
  /// oldest going beyond [askHistoryKept]; the same question as the
  /// newest again, or one without words, is not kept twice.
  void noteAskQuestion(String question) {
    final asked = question.trim();
    final kept = askHistory();
    if (asked.isEmpty || (kept.isNotEmpty && kept.last == asked)) return;
    final out = [...kept, asked];
    setLocalSetting(
      askHistoryKey,
      jsonEncode(out.sublist(max(0, out.length - askHistoryKept))),
    );
  }

  static AskThreadEntry _without(AskThreadEntry entry, Set<String> gone) {
    final answer = entry.answer;
    final notes = [
      for (final id in answer.notes)
        if (!gone.contains(id)) id,
    ];
    final read = [
      for (final id in answer.read)
        if (!gone.contains(id)) id,
    ];
    // Only the links of the Notes left out go: the others were read.
    final (text, _) = checkedAnswer(answer.text, [...notes, ...read]);
    return AskThreadEntry(
      question: entry.question,
      answer: AskAnswer(
        text: text,
        notes: notes,
        read: read,
        cut: answer.cut,
        unchecked: answer.unchecked,
      ),
      provider: entry.provider,
      model: entry.model,
      kept: gone.contains(entry.kept) ? null : entry.kept,
      added: gone.contains(entry.added) ? null : entry.added,
    );
  }
}
