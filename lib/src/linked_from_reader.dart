import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'sync_runner.dart';

/// Who links to which Note, read at the log's mark [seq] (obf-1161): by
/// the id linked to, the ids of the Notes linking to it with the Area
/// each is filed into ([Backlinks.linking]).
class LinkedFromRead {
  final Map<String, List<(String, String?)>> linking;
  final int seq;

  const LinkedFromRead(this.linking, this.seq);
}

/// Where the links between Notes are worked out (obf-1161): the app in
/// an isolate of their own ([IsolateLinkedFromReader]), so a list draws
/// on while they are read; tests on the store they read
/// ([InlineLinkedFromReader]), whose answer comes at once.
abstract interface class LinkedFromReader {
  FutureOr<LinkedFromRead> read(Store store);
}

/// Reads on the store the app reads, in its isolate; the answer comes at
/// once.
class InlineLinkedFromReader implements LinkedFromReader {
  const InlineLinkedFromReader();

  @override
  LinkedFromRead read(Store store) => _read(store);
}

/// Reads in an isolate of its own, on a connection of its own to the
/// database at [path] (SQLite WAL), as the Agenda's reads do (#207).
class IsolateLinkedFromReader implements LinkedFromReader {
  final String path;

  const IsolateLinkedFromReader(this.path);

  @override
  Future<LinkedFromRead> read(Store store) => runIsolated(store, path, _read);
}

/// The mark first: a change while the links are read leaves the result
/// older than the log, and it is read again when next asked.
LinkedFromRead _read(Store store) {
  final seq = store.currentSeq();
  return LinkedFromRead(Backlinks(store).linking(), seq);
}

/// The links between Notes the app last read, shown while a newer read
/// runs (obf-1161). [to] hands out what is held and asks for a newer
/// read when the log moved on; one read at a time. When a read from
/// [reader] arrives later, the listeners hear of it and look again with
/// [held], which asks for nothing, so a sync writing on does not keep
/// the reads going by itself.
class LinkedFromCache extends ChangeNotifier {
  final Store store;
  final LinkedFromReader reader;

  LinkedFromCache(this.store, this.reader);

  LinkedFromRead? _held;
  var _reading = false;
  var _disposed = false;

  /// Whether [to] was asked while a read ran: once it is in, read again
  /// if the log moved on meanwhile.
  var _askedMeanwhile = false;

  /// The Notes linking to [noteId] as last read, newest capture first,
  /// those filed into an Area of [closed] left out; a newer read is
  /// asked for when the log moved on since.
  List<Note> to(String noteId, {Set<String> closed = const {}}) {
    _readIfOlder();
    return held(noteId, closed: closed);
  }

  /// What [to] gives without asking for a newer read.
  List<Note> held(String noteId, {Set<String> closed = const {}}) {
    final linking = _held?.linking[noteId];
    if (linking == null) return const [];
    final notes = Notes(store);
    final places = Places(store);
    return [
      for (final (id, _) in linking)
        // Gone since it was read: left out until the next read. Filed
        // where it is now, so a move into a locked Area counts at once.
        if (notes.byId(id) case final note?
            when !note.isTrashed &&
                !note.isMerged &&
                !closed.contains(_areaOf(places, note.place)))
          note,
    ];
  }

  static String? _areaOf(Places places, String? place) =>
      place == null ? null : places.topicById(place)?.areaId ?? place;

  void _readIfOlder() {
    if (_reading) {
      _askedMeanwhile = true;
      return;
    }
    if (_held?.seq == store.currentSeq()) return;
    _reading = true;
    final FutureOr<LinkedFromRead> read;
    try {
      read = reader.read(store);
    } on Object {
      _reading = false;
      rethrow;
    }
    if (read is LinkedFromRead) {
      // At once: the caller shows it, nobody needs to hear of it.
      _held = read;
      _reading = false;
      return;
    }
    unawaited(() async {
      try {
        _held = await read;
      } on Object {
        // Kept what was held; the next look asks again.
      } finally {
        _reading = false;
        if (!_disposed) {
          if (_askedMeanwhile) {
            _askedMeanwhile = false;
            _readIfOlder();
          }
          notifyListeners();
        }
      }
    }());
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The app's [LinkedFromCache] for the screens below.
class LinkedFromScope extends InheritedWidget {
  final LinkedFromCache linkedFrom;

  const LinkedFromScope({
    super.key,
    required this.linkedFrom,
    required super.child,
  });

  /// The app's [LinkedFromCache], or null where there is none; read once, so
  /// it does not listen.
  static LinkedFromCache? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LinkedFromScope>()?.linkedFrom;

  @override
  bool updateShouldNotify(LinkedFromScope oldWidget) =>
      linkedFrom != oldWidget.linkedFrom;
}

/// Builds [builder] with the Notes [read] gives, and again when
/// [linkedFrom] read anew and they changed: only this card is drawn
/// again, not the list it is in.
class LinkedFromListener extends StatefulWidget {
  final LinkedFromCache linkedFrom;

  /// What is held now, without asking for a newer read.
  final List<Note> Function() held;

  /// The first look, which may ask for a newer read.
  final List<Note> Function() read;
  final Widget Function(List<Note> linking) builder;

  const LinkedFromListener({
    super.key,
    required this.linkedFrom,
    required this.held,
    required this.read,
    required this.builder,
  });

  @override
  State<LinkedFromListener> createState() => _LinkedFromListenerState();
}

class _LinkedFromListenerState extends State<LinkedFromListener> {
  late List<Note> _linking = widget.read();

  @override
  void initState() {
    super.initState();
    widget.linkedFrom.addListener(_changed);
  }

  @override
  void didUpdateWidget(LinkedFromListener oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.linkedFrom != widget.linkedFrom) {
      oldWidget.linkedFrom.removeListener(_changed);
      widget.linkedFrom.addListener(_changed);
    }
    _linking = widget.read();
  }

  void _changed() {
    final now = widget.held();
    if (_same(now, _linking)) return;
    setState(() => _linking = now);
  }

  static bool _same(List<Note> a, List<Note> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id || a[i].text != b[i].text) return false;
    }
    return true;
  }

  @override
  void dispose() {
    widget.linkedFrom.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_linking);
}
