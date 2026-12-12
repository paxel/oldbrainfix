import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3/sqlite3.dart';

import 'ai_task.dart';
import 'blobs.dart';
import 'conflicts.dart';
import 'entry.dart';
import 'hidden_from_ai.dart';
import 'pending.dart';
import 'photos.dart';
import 'shared_areas.dart';
import 'signing.dart';
import 'sync.dart';

/// The version of the tables this version keeps the log in, recorded as
/// the database's `user_version` (ADR 0034). 0, SQLite's own default, is
/// a database from before the version was recorded: the same tables.
const storeVersion = 1;

/// How long a write waits for another connection's write lock.
const _busyWait = Duration(seconds: 5);

/// SQLite's result code for a database another connection has locked.
const _sqliteBusy = 5;

/// A database a newer version of the app saved (ADR 0034): this version
/// does not open it, and nothing in it changed.
class StoreNeedsUpdate implements Exception {
  /// The `user_version` it was saved with.
  final int version;

  const StoreNeedsUpdate(this.version);

  @override
  String toString() => 'StoreNeedsUpdate($version)';
}

/// The log: an append-only entry log over SQLite with a latest-wins
/// projection (ADR 0002). All reads and writes are synchronous.
///
/// The store never reads the wall clock on its own: [clock] is handed in,
/// so tests and the fixture generator get a reproducible log.
///
/// Photo, voice recording, attached file and own sound bytes live
/// outside the log, content-addressed by SHA-256: `photos`, `audio`,
/// `files` and `sounds` directories next to the database file,
/// or memory for [Store.inMemory].
///
/// Pending Changes (ADR 0022) lie beside it, in a `pending` directory:
/// every read of what the log holds now ([history], [currentFields] and
/// the lists of entities and fields) sees the shown sets on top of it;
/// what is held, passed on, numbered or trusted reads the log alone.
class Store {
  final Database _db;
  final Blobs _photos;
  final Blobs _audio;

  /// The files attached to Notes (ADR 0047), kept as they are.
  final Blobs _files;

  /// The sounds of one's own of Routines (obf-1258, ADR 0086), kept as
  /// they are.
  final Blobs _sounds;
  final PendingFiles _pendingFiles;

  /// Where the store reads "now" for [Entry.recorded] and default dates.
  final DateTime Function() clock;

  Store._(
    this._db,
    this.clock,
    this._photos,
    this._audio,
    this._files,
    this._sounds,
    this._pendingFiles,
  );

  final _listeners = <void Function()>[];
  var _inBatch = false;

  /// Whether the log or a pending set changed in the batch running.
  var _changedInBatch = false;

  /// Calls [listener] after every change to the log: after each append,
  /// or once a [batch] is committed. Local settings do not count.
  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  final _profileListeners = <void Function()>[];

  /// Calls [listener] after the own Profile changed, or a question about
  /// it came or went (ADR 0017): from the Profile page, or from another
  /// of the user's Devices in a sync.
  void addProfileListener(void Function() listener) =>
      _profileListeners.add(listener);

  void removeProfileListener(void Function() listener) =>
      _profileListeners.remove(listener);

  /// Tells the [addProfileListener] listeners that the own Profile
  /// changed.
  void profileChanged() {
    for (final listener in List.of(_profileListeners)) {
      listener();
    }
  }

  var _elsewhere = 0;

  /// How often [changedElsewhere] was told: what is kept beside the
  /// store from its local settings is read again after it.
  @internal
  int get elsewhere => _elsewhere;

  /// Another connection to the same database wrote, such as the automatic
  /// sync in an isolate of its own (#225): what was worked out or read is
  /// forgotten and the listeners hear of it, as after a change here; with
  /// [profile], the Profile listeners too.
  void changedElsewhere({bool profile = false}) {
    _elsewhere++;
    _changed();
    if (profile) profileChanged();
  }

  void _changed() {
    _forget();
    if (_inBatch) {
      _changedInBatch = true;
      return;
    }
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  /// Forgets what was worked out or read of the log.
  void _forget() {
    _judgement = null;
    _overlay = null;
    _shownJudged = null;
    _overlayAi = null;
    _shownJudgedAi = null;
    _forgetWorkedOut();
  }

  /// Opens an on-disk store, creating it if needed. [newKey] makes the
  /// Device's signing key on first open; fixtures pass a fixed one.
  factory Store.open(
    String path, {
    DateTime Function() clock = DateTime.now,
    SigningKey Function() newKey = SigningKey.generate,
  }) {
    final db = sqlite3.open(path);
    // Before the directories beside it are made: a database of a newer
    // version leaves everything as it was.
    _savedVersion(db);
    final dir = File(path).parent.path;
    return _init(
      db,
      clock,
      newKey,
      FileBlobs('$dir/photos'),
      FileBlobs('$dir/audio'),
      FileBlobs('$dir/files'),
      FileBlobs('$dir/sounds'),
      FilePendingFiles('$dir/pending'),
    );
  }

  /// Opens a throwaway in-memory store (tests).
  factory Store.inMemory({
    DateTime Function() clock = DateTime.now,
    SigningKey Function() newKey = SigningKey.generate,
  }) => _init(
    sqlite3.openInMemory(),
    clock,
    newKey,
    MemoryBlobs(),
    MemoryBlobs(),
    MemoryBlobs(),
    MemoryBlobs(),
    MemoryPendingFiles(),
  );

  /// The version [db] was saved with; [StoreNeedsUpdate], with [db]
  /// closed, for one of a newer version. Reads only, so such a database
  /// stays as it was.
  static int _savedVersion(Database db) {
    final version = db.select('PRAGMA user_version').first.columnAt(0) as int;
    if (version != 0 && version != storeVersion) {
      db.close();
      throw StoreNeedsUpdate(version);
    }
    return version;
  }

  static Store _init(
    Database db,
    DateTime Function() clock,
    SigningKey Function() newKey,
    Blobs photos,
    Blobs audio,
    Blobs files,
    Blobs sounds,
    PendingFiles pending,
  ) {
    // The background sync may hold the file a moment while the app opens:
    // a write waits for it instead of failing.
    db.execute('PRAGMA busy_timeout = ${_busyWait.inMilliseconds}');
    // Read before anything is written: a database of a newer version is
    // left exactly as it was.
    final version = _savedVersion(db);
    db.execute('''
      PRAGMA journal_mode = WAL;
      CREATE TABLE IF NOT EXISTS entries (
        seq      INTEGER PRIMARY KEY AUTOINCREMENT,
        device   TEXT NOT NULL,
        dseq     INTEGER NOT NULL,
        entity   TEXT NOT NULL,
        field    TEXT NOT NULL,
        value    TEXT,
        date     TEXT NOT NULL,
        author   TEXT NOT NULL,
        recorded TEXT NOT NULL,
        sig      TEXT,
        ctx      TEXT,
        raw      TEXT,
        v        INTEGER
      );
      CREATE TABLE IF NOT EXISTS local_settings (
        key   TEXT PRIMARY KEY,
        value TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS axt_state (
        key   TEXT PRIMARY KEY,
        value BLOB NOT NULL
      );
      CREATE TABLE IF NOT EXISTS moments (
        id    INTEGER PRIMARY KEY AUTOINCREMENT,
        seq   INTEGER NOT NULL,
        cause TEXT NOT NULL,
        label TEXT,
        at    TEXT NOT NULL
      );
      CREATE UNIQUE INDEX IF NOT EXISTS idx_entries_device_dseq
        ON entries (device, dseq);
      CREATE INDEX IF NOT EXISTS idx_entries_entity_field
        ON entries (entity, field);
      CREATE INDEX IF NOT EXISTS idx_entries_types
        ON entries (value) WHERE field = '\$type';
    ''');
    // Today's tables: a database from before the version was recorded
    // gets it. A later version adds its steps here, one per version.
    if (version == 0) db.execute('PRAGMA user_version = $storeVersion');
    final store = Store._(db, clock, photos, audio, files, sounds, pending);
    if (store.localSetting('device') == null) {
      final key = newKey();
      store.setLocalSetting('device', deviceIdFromKey(key.publicKey));
      store.setLocalSetting('signseed', key.seedHex);
    }
    store._loadPending();
    return store;
  }

  void close() {
    for (final statement in _prepared.values) {
      statement.close();
    }
    _prepared.clear();
    _db.close();
  }

  /// The statements of the reads that run again and again, each prepared
  /// once: preparing it anew was most of what a read of one entity took
  /// (obf-1069).
  final _prepared = <String, PreparedStatement>{};

  /// What [sql] selects with [args], its statement prepared once and kept
  /// for every later call. Only for a text that stays the same: one that
  /// names a varying number of values goes to the database itself.
  ResultSet _select(String sql, [List<Object?> args = const []]) {
    final statement = _prepared[sql] ??= _db.prepare(
      sql,
      persistent: true,
      checkNoTail: true,
    );
    return statement.select(args);
  }

  /// This installation's stable device id; created once.
  String get deviceId =>
      localSetting('device') ??
      (throw StateError('the store was opened without a device id'));

  SigningKey? _signingKey;

  /// This Device's signing key.
  SigningKey get signingKey => _signingKey ??= SigningKey.fromSeed(
    fromHex(
      localSetting('signseed') ??
          (throw StateError('the store was opened without a signing seed')),
    ),
  );

  /// Author name stamped on own entries.
  String get author => localSetting('author') ?? '';

  /// The local setting that makes a store a Legacy space (obf-1202, ADR
  /// 0066): when the Backup in it was made and whose it is.
  static const legacySpaceKey = 'legacySpace';

  /// Whether this store is a Legacy space: a Backup a Legacy Contact
  /// opened, read and written here alone. Nothing of it is synced or
  /// paired, nothing goes out in the owner's name, and nothing of it
  /// rings.
  bool get isLegacySpace => localSetting(legacySpaceKey) != null;

  // ------------------------------------------------------ local settings

  /// A setting of this Device. Never synced (ADR 0008).
  String? localSetting(String key) {
    final rows = _select('SELECT value FROM local_settings WHERE key = ?', [
      key,
    ]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  /// Sets [key] to [value], unless what [key] holds a later version of
  /// the app wrote ([laterSetting]): that stays as it is, and an update
  /// notice says so ([UpdateNotices.settingsSource]).
  void setLocalSetting(String key, String value) {
    _refuseWhileDrafting();
    if (_keepsLater(key)) return;
    _db.execute(
      'INSERT OR REPLACE INTO local_settings (key, value) VALUES (?, ?)',
      [key, value],
    );
  }

  /// Removes [key], unless a later version wrote it, as [setLocalSetting].
  void removeLocalSetting(String key) {
    _refuseWhileDrafting();
    if (_keepsLater(key)) return;
    _db.execute('DELETE FROM local_settings WHERE key = ?', [key]);
  }

  /// The own Profile's record, whose later structure has a rule of its
  /// own (ADR 0034): another of the user's Devices may replace it.
  static const _ownProfileRecord = 'profile';

  /// Whether [key] holds a setting of a later version, kept as it is;
  /// noted for the update notice.
  bool _keepsLater(String key) {
    if (key == _ownProfileRecord) return false;
    final held = localSetting(key);
    if (held == null || !laterSetting(held)) return false;
    noteUpdateNeeded(UpdateNotices.settingsSource, UpdateNeeded.here);
    return true;
  }

  /// Every setting of this Device whose key starts with [prefix], as
  /// (key, value), by key.
  List<(String, String)> localSettingsWithPrefix(String prefix) => [
    for (final r in _db.select(
      'SELECT key, value FROM local_settings WHERE substr(key, 1, ?) = ? '
      'ORDER BY key',
      [prefix.length, prefix],
    ))
      (r['key'] as String, r['value'] as String),
  ];

  // -------------------------------------------------------------- photos

  /// Keeps the photo [bytes] without their metadata ([stripJpegMetadata])
  /// and returns the hash it is kept under. The same photo twice is kept
  /// once.
  String putPhoto(Uint8List bytes) {
    _refuseWhileDrafting();
    final clean = stripJpegMetadata(bytes);
    final hash = sha256.convert(clean).toString();
    _photos.put(hash, clean);
    return hash;
  }

  /// The bytes of the photo [hash], or null when they are not here.
  Uint8List? photo(String hash) => _photos.get(hash);

  // --------------------------------------------------------------- audio

  /// Keeps the voice recording [bytes] as they are and returns the hash
  /// it is kept under. The same recording twice is kept once.
  String putAudio(Uint8List bytes) {
    _refuseWhileDrafting();
    final hash = sha256.convert(bytes).toString();
    _audio.put(hash, bytes);
    return hash;
  }

  /// The bytes of the voice recording [hash], or null when they are not
  /// here.
  Uint8List? audio(String hash) => _audio.get(hash);

  // --------------------------------------------------------------- files

  /// Keeps the bytes of a file attached to a Note as they are and returns
  /// the hash they are kept under (ADR 0047). The same file twice is
  /// kept once.
  String putFile(Uint8List bytes) {
    _refuseWhileDrafting();
    final hash = sha256.convert(bytes).toString();
    _files.put(hash, bytes);
    return hash;
  }

  /// The bytes of the attached file [hash], or null when they are not
  /// here.
  Uint8List? file(String hash) => _files.get(hash);

  /// Whether the bytes of the attached file [hash] are here, without
  /// reading them.
  bool hasFile(String hash) => _files.has(hash);

  // -------------------------------------------------------------- sounds

  /// Keeps the bytes of a Routine's sound of one's own as they are and
  /// returns the hash they are kept under (obf-1258, ADR 0086). The same
  /// sound twice is kept once.
  String putSound(Uint8List bytes) {
    _refuseWhileDrafting();
    final hash = sha256.convert(bytes).toString();
    _sounds.put(hash, bytes);
    return hash;
  }

  /// The bytes of the sound of one's own [hash], or null when they are
  /// not here.
  Uint8List? sound(String hash) => _sounds.get(hash);

  /// The photos, the voice recordings, the attached files and the sounds
  /// of one's own kept here, to read them off this isolate, as a Pack is
  /// written ([PackWrite]).
  ({Blobs photos, Blobs audio, Blobs files, Blobs sounds}) get blobs =>
      (photos: _photos, audio: _audio, files: _files, sounds: _sounds);

  /// The blobs of [kind]: `photo`, `audio`, `file` or `sound`.
  Blobs? _blobsOf(String kind) => switch (kind) {
    'photo' => _photos,
    'audio' => _audio,
    'file' => _files,
    'sound' => _sounds,
    _ => null,
  };

  /// The bytes of the [kind] (`photo`, `audio`, `file` or `sound`) blob
  /// [hash], or null.
  Uint8List? blob(String kind, String hash) => _blobsOf(kind)?.get(hash);

  /// Whether the bytes of the [kind] blob [hash] are here, without
  /// reading them.
  bool hasBlob(String kind, String hash) => _blobsOf(kind)?.has(hash) ?? false;

  /// Lets go of the bytes of the [kind] blob [hash]; returns whether
  /// they were here. Only the log says when that is right (ADR 0020).
  bool dropBlob(String kind, String hash) {
    _refuseWhileDrafting();
    return _blobsOf(kind)?.remove(hash) ?? false;
  }

  /// Keeps [bytes] another Device holds under [hash], as they are: they
  /// were made the way this Device makes them over there. Bytes whose
  /// SHA-256 is not [hash], or of an unknown [kind], are not kept;
  /// returns whether they were.
  bool putBlob(String kind, String hash, Uint8List bytes) {
    _refuseWhileDrafting();
    if (sha256.convert(bytes).toString() != hash) return false;
    final blobs = _blobsOf(kind);
    if (blobs == null) return false;
    blobs.put(hash, bytes);
    // What reads a file, a photo or a recording hears its bytes came,
    // as it did when every batch of a sync told the listeners (#339).
    _changed();
    return true;
  }

  // ----------------------------------------------------------------- log

  /// Appends one fact under this Device, signed. [date] defaults to now.
  /// An edit to a field concurrent edits are a Conflict on carries its
  /// causal context ([Entry.ctx]). Its number is read and taken in one
  /// transaction, so another connection's append waits for it instead of
  /// taking the same number (#207).
  Entry append(String entity, String field, String? value, {DateTime? date}) {
    // Inside an AI Task's drafting it is a Pending Change instead
    // (obf-1288, [AiTask.drafting]).
    if (drafter case final draft?) return draft(entity, field, value, date);
    if (_db.autocommit) {
      return batch(() => append(entity, field, value, date: date));
    }
    final now = clock().toUtc();
    final device = deviceId;
    final vector = _heldVector();
    final dseq = (vector[device] ?? 0) + 1;
    final unit = conflictUnit(field);
    final ctx = unit == null ? null : _context(entity, unit, device, vector);
    final dateIso = (date ?? now).toUtc().toIso8601String();
    final recordedIso = now.toIso8601String();
    final sig = signingKey.sign(
      entryBytes(
        device: device,
        dseq: dseq,
        entity: entity,
        field: field,
        value: value,
        dateIso: dateIso,
        author: author,
        recordedIso: recordedIso,
        ctx: ctx,
      ),
    );
    _db.execute(
      'INSERT INTO entries (device, dseq, entity, field, value, date, author, recorded, sig, ctx) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        device,
        dseq,
        entity,
        field,
        value,
        dateIso,
        author,
        recordedIso,
        sig,
        ctx,
      ],
    );
    final held = _judgement;
    _changed();
    final entry = _entries(
      'SELECT * FROM entries WHERE device = ? AND dseq = ?',
      [device, dseq],
    ).single;
    if (held != null) _judgement = _judgedWith(held, entry);
    return entry;
  }

  /// The causal context of a write to [unit] on [entity] by [device]
  /// holding [vector]: how far it has seen every other Device that wrote
  /// the unit here; null when nobody wrote it yet. What the shown pending
  /// sets hold of other Devices counts as seen (ADR 0022): the user saw
  /// it when they wrote.
  String? _context(
    String entity,
    String unit,
    String device,
    Map<String, int> vector,
  ) {
    final fields = conflictUnitFields(unit);
    final seen = Map.of(vector);
    final received = [
      for (final e in _shown)
        if (e.device != device) e,
    ];
    for (final e in received) {
      if (e.dseq > (seen[e.device] ?? 0)) seen[e.device] = e.dseq;
    }
    final writers = {
      for (final r in _db.select(
        'SELECT DISTINCT device FROM entries WHERE $_applied AND entity = ? '
        'AND field IN '
        '(${List.filled(fields.length, '?').join(', ')})',
        [entity, ...fields],
      ))
        r['device'] as String,
      for (final e in received)
        if (e.entity == entity && fields.contains(e.field)) e.device,
    };
    if (writers.isEmpty) return null;
    return encodeContext({
      for (final d in writers)
        if (d != device) d: seen[d] ?? 0,
    });
  }

  /// Takes in an entry another Device wrote, as it is; one already held
  /// by (device, dseq) is skipped. Returns whether it was new. The caller
  /// checks its signature first. What it came as is kept when this
  /// version would write it otherwise ([Entry.raw]), and its version
  /// when it is not 1.
  bool insert(Entry e) {
    _db.execute(
      'INSERT OR IGNORE INTO entries (device, dseq, entity, field, value, date, author, recorded, sig, ctx, raw, v) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        e.device,
        e.dseq,
        e.entity,
        e.field,
        e.value,
        e.date.toUtc().toIso8601String(),
        e.author,
        e.recorded.toUtc().toIso8601String(),
        e.sig,
        e.ctx,
        e.raw,
        e.v == 1 ? null : e.v,
      ],
    );
    final added = _db.updatedRows > 0;
    if (added) _changed();
    return added;
  }

  /// Whether the entry (device, dseq) is held.
  bool holds(String device, int dseq) => _db.select(
    'SELECT 1 FROM entries WHERE device = ? AND dseq = ?',
    [device, dseq],
  ).isNotEmpty;

  /// Every entry a Device holding [vector] lacks, by (device, dseq).
  List<Entry> entriesSince(Map<String, int> vector) => [
    for (final e in _entries('SELECT * FROM entries ORDER BY device, dseq'))
      if (e.dseq > (vector[e.device] ?? 0)) e,
  ];

  /// The (entity, field) pairs whose field starts with [prefix], by
  /// entity and field.
  List<(String, String)> fieldsWithPrefix(String prefix) {
    final logged = [
      for (final r in _db.select(
        'SELECT DISTINCT entity, field FROM entries '
        'WHERE $_applied AND substr(field, 1, ?) = ? '
        'ORDER BY entity, field',
        [prefix.length, prefix],
      ))
        (r['entity'] as String, r['field'] as String),
    ];
    final seen = logged.toSet();
    final pending = [
      for (final e in _shown)
        if (e.field.startsWith(prefix) && seen.add((e.entity, e.field)))
          (e.entity, e.field),
    ];
    final all = pending.isEmpty
        ? logged
        : ([...logged, ...pending]..sort((a, b) {
            final byEntity = _compareBytes(a.$1, b.$1);
            return byEntity != 0 ? byEntity : _compareBytes(a.$2, b.$2);
          }));
    if (!readsForAi) return all;
    return [
      for (final pair in all)
        if (!aiHides(pair.$1)) pair,
    ];
  }

  /// Which Device wrote which of [fields] on which entity, as (entity,
  /// field, device), each once.
  List<(String, String, String)> writersOf(List<String> fields) {
    final logged = [
      for (final r in _db.select(
        'SELECT DISTINCT entity, field, device FROM entries '
        'WHERE $_applied AND field IN '
        '(${List.filled(fields.length, '?').join(', ')})',
        fields,
      ))
        (r['entity'] as String, r['field'] as String, r['device'] as String),
    ];
    final seen = logged.toSet();
    return [
      ...logged,
      for (final e in _shown)
        if (fields.contains(e.field) && seen.add((e.entity, e.field, e.device)))
          (e.entity, e.field, e.device),
    ];
  }

  /// Whether any entry ever wrote [field].
  bool mentions(String field) =>
      _db.select(
        'SELECT 1 FROM entries WHERE $_applied AND field = ? LIMIT 1',
        [field],
      ).isNotEmpty ||
      _shown.any((e) => e.field == field);

  /// The log's high-water mark: the local handle of the newest entry, 0
  /// for an empty log. `seq` is AUTOINCREMENT, so a mark keeps meaning
  /// the same moment.
  int currentSeq() =>
      _select('SELECT COALESCE(MAX(seq), 0) AS n FROM entries').first['n']
          as int;

  // ------------------------------------------------------------ moments

  /// Records a Moment at the mark [seq], at the store's now unless [at]
  /// says when (a restored one): why ([cause]) and with whom or what
  /// ([label]). Returns its id.
  int addMoment({
    required int seq,
    required String cause,
    String? label,
    DateTime? at,
  }) {
    _db.execute(
      'INSERT INTO moments (seq, cause, label, at) VALUES (?, ?, ?, ?)',
      [seq, cause, label, (at ?? clock()).toUtc().toIso8601String()],
    );
    return _db.lastInsertRowId;
  }

  /// Every Moment as stored, newest first.
  List<({int id, int seq, String cause, String? label, DateTime at})>
  momentRows() => [
    for (final r in _db.select(
      'SELECT id, seq, cause, label, at FROM moments ORDER BY seq DESC, id DESC',
    ))
      (
        id: r['id'] as int,
        seq: r['seq'] as int,
        cause: r['cause'] as String,
        label: r['label'] as String?,
        at: DateTime.parse(r['at'] as String),
      ),
  ];

  /// Every entry written after the mark [seq], in log order: what a
  /// Moment at [seq] is the state before.
  List<Entry> entriesAfter(int seq) =>
      _entries('SELECT * FROM entries WHERE seq > ? ORDER BY seq', [seq]);

  /// Takes the write lock, waiting up to [_busyWait] for another
  /// connection to let go of it. SQLite's own wait ends early when a
  /// signal cuts its sleep short, as the Dart VM's profiler does, so a
  /// lock still taken is waited for here too.
  void _beginImmediate() {
    final until = DateTime.now().add(_busyWait);
    while (true) {
      try {
        _db.execute('BEGIN IMMEDIATE');
        return;
      } on SqliteException catch (e) {
        if (e.resultCode != _sqliteBusy || DateTime.now().isAfter(until)) {
          rethrow;
        }
        sleep(const Duration(milliseconds: 20));
      }
    }
  }

  /// Runs [body] in one transaction. A batch inside another one joins
  /// it: the outer one commits, or rolls back on an error from anywhere
  /// inside, and listeners hear it once. It takes the database's write
  /// lock as it begins: another connection's batch waits until it is
  /// done (#207), and what [body] reads is still so when it writes.
  T batch<T>(T Function() body) {
    if (!_db.autocommit) return body();
    _beginImmediate();
    _inBatch = true;
    _changedInBatch = false;
    final T result;
    try {
      result = body();
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      _judgement = null;
      _forgetWorkedOut();
      _dropHeld();
      rethrow;
    } finally {
      _inBatch = false;
    }
    // The listeners hear of it only when the log or a pending set
    // changed: a sync that brought nothing made every page, the Agenda
    // and the alarms read again, on the app's thread (#339).
    if (_changedInBatch) {
      _changed();
    } else {
      _forget();
    }
    return result;
  }

  /// How far this Device holds each Device's entries, as it tells other
  /// Devices: the newest dseq held, raised to the newest a blocked
  /// person's Device had refused, so nobody sends them again; after an
  /// unblock, below the first refused one that is not back yet and lay in
  /// a Shared Area this Device still holds a role in, so they are sent
  /// again (ADR 0021).
  Map<String, int> versionVector() {
    final vector = _heldVector();
    for (final (device, mark) in refusalMarks()) {
      final held = vector[device] ?? 0;
      if (!mark.released) {
        if (mark.high > held) vector[device] = mark.high;
        continue;
      }
      final missing = _firstWanted(device, mark);
      if (missing == null || missing > held) continue;
      if (missing - 1 > 0) {
        vector[device] = missing - 1;
      } else {
        vector.remove(device);
      }
    }
    return vector;
  }

  /// The first dseq of [mark]'s runs not held here whose scope this
  /// Device holds a role in; null when there is none.
  int? _firstWanted(String device, RefusalMark mark) {
    for (final run in mark.runs) {
      if (!_wants(run)) continue;
      final missing = _firstMissing(device, run.from, run.to);
      if (missing != null) return missing;
    }
    return null;
  }

  /// Whether what was refused in [run] can come back: it lay in a Shared
  /// Area this Device holds a role in now.
  bool _wants(RefusedRun run) =>
      judged.areas[run.scope]?.grantOf(deviceId) != null;

  /// The newest dseq held from each Device.
  Map<String, int> _heldVector() => {
    for (final row in _db.select(
      'SELECT device, MAX(dseq) AS m FROM entries GROUP BY device',
    ))
      row['device'] as String: row['m'] as int,
  };

  /// The lowest dseq of [device] from [low] to [high] not held; null when
  /// all of them are.
  int? _firstMissing(String device, int low, int high) {
    var next = low;
    for (final r in _db.select(
      'SELECT dseq FROM entries WHERE device = ? AND dseq BETWEEN ? AND ? '
      'ORDER BY dseq',
      [device, low, high],
    )) {
      if (r['dseq'] as int != next) return next;
      next++;
    }
    return next > high ? null : next;
  }

  // ------------------------------------------------------------- pending

  /// The local setting that says a pending set was accepted, written with
  /// what Accept wrote: a restart before its file is gone deletes it.
  static const acceptedPendingPrefix = 'pending:';

  final _pending = <String, PendingSet>{};
  List<Entry>? _overlay;
  JudgedLog? _shownJudged;

  /// The same as the AI sees them inside [forAi] while an AI Task waits
  /// on the phone, not shown to anyone else ([_aiSeesDrafts]).
  List<Entry>? _overlayAi;
  JudgedLog? _shownJudgedAi;

  /// Where [append] goes inside [AiTask.drafting] (obf-1288): the draft
  /// of the change into the AI Task, checked; null outside it.
  @internal
  Entry Function(String entity, String field, String? value, DateTime? date)?
  drafter;

  /// An error inside [AiTask.drafting]: what is no entry cannot wait for
  /// Accept, nor be left behind by a Reject, as the desktop core's
  /// `refuse_while_drafting`.
  void _refuseWhileDrafting() {
    if (drafter != null) {
      throw StateError('an AI Task writes only Pending Changes');
    }
  }

  /// Whether the reads see the drafts of an AI Task that is not shown
  /// (obf-1288): as the AI sees the store ([forAi]), so that a tool reads
  /// what the tools before it drafted, as on the desktop, where the set
  /// is shown; nothing else on the phone sees them before Accept.
  bool get _aiSeesDrafts =>
      _aiDepth > 0 &&
      _pending.values.any((s) => !s.shown && s.kind == aiTaskPendingKind);

  /// The set [id] as its file holds it now, and so as this store shows
  /// it from now on: another store open on the same file, such as the
  /// phone's background sync, may have changed or ended it. Null when it
  /// is gone, or accepted and its file not deleted yet.
  @internal
  PendingSet? freshPendingSet(String id) {
    final text = localSetting('$acceptedPendingPrefix$id') == null
        ? _pendingFiles.read(id)
        : null;
    final set = text == null ? null : PendingSet.parse(text);
    final fresh = set != null && set.id == id ? set : null;
    _cachePending(id, fresh);
    return fresh;
  }

  /// Every pending set as the files hold them now, the oldest first.
  @internal
  List<PendingSet> freshPendingSets() {
    final files = _pendingFiles.readAll();
    for (final id in _pending.keys.toList()) {
      if (!files.containsKey(id)) _cachePending(id, null);
    }
    for (final MapEntry(key: id, value: text) in files.entries) {
      final set = localSetting('$acceptedPendingPrefix$id') == null
          ? PendingSet.parse(text)
          : null;
      _cachePending(id, set != null && set.id == id ? set : null);
    }
    return sortedPendingSets();
  }

  /// Shows [set] as the set [id] from now on, none for null. What the
  /// reads worked out goes; nobody is told, since this comes from a read.
  void _cachePending(String id, PendingSet? set) {
    final held = _pending[id];
    if (set == null) {
      if (held == null) return;
      _pending.remove(id);
    } else {
      if (held != null && held.encode() == set.encode()) return;
      _pending[id] = set;
    }
    _overlay = null;
    _shownJudged = null;
    _overlayAi = null;
    _shownJudgedAi = null;
    _forgetWorkedOut();
  }

  /// The pending sets, the oldest first.
  @internal
  List<PendingSet> sortedPendingSets() =>
      _pending.values.toList()..sort((a, b) {
        final byMade = a.made.compareTo(b.made);
        return byMade != 0 ? byMade : a.id.compareTo(b.id);
      });

  /// Keeps [set] in its file and shows it where it is shown.
  @internal
  void keepPendingSet(PendingSet set) {
    _pendingFiles.write(set.id, set.encode());
    _pending[set.id] = set;
    _changed();
  }

  /// Deletes the set [id] and its file, and the mark of its Accept.
  @internal
  void forgetPendingSet(String id) {
    _pendingFiles.remove(id);
    removeLocalSetting('$acceptedPendingPrefix$id');
    if (_pending.remove(id) != null) _changed();
  }

  /// Takes in the sets a restart left. One accepted before its file was
  /// gone is gone now; a file that is no set this version reads stays on
  /// disk, unread.
  void _loadPending() {
    final files = _pendingFiles.readAll();
    for (final MapEntry(key: id, value: text) in files.entries) {
      if (localSetting('$acceptedPendingPrefix$id') != null) {
        forgetPendingSet(id);
        continue;
      }
      final set = PendingSet.parse(text);
      if (set != null && set.id == id) _pending[id] = set;
    }
    for (final (key, _) in localSettingsWithPrefix(acceptedPendingPrefix)) {
      final id = key.substring(acceptedPendingPrefix.length);
      if (!files.containsKey(id)) removeLocalSetting(key);
    }
  }

  /// The changes of the shown pending sets as entries, oldest set first,
  /// each set in the order its changes came: a draft as this Device's,
  /// numbered below zero, so it is numbered nowhere; a received entry
  /// as it came, unless the log holds it by now. Only what this version
  /// applies, and nothing an edit of the user's own made since gives way
  /// to at Accept ([PendingChanges.givesWay]): the reads show what Accept
  /// will keep.
  List<Entry> get _shown => _aiSeesDrafts
      ? _overlayAi ??= _overlayOf(ai: true)
      : _overlay ??= _overlayOf(ai: false);

  /// [_shown] worked out, with the AI Tasks not shown when [ai].
  List<Entry> _overlayOf({required bool ai}) => _seeingAll<List<Entry>>(() {
    if (_pending.isEmpty) return const <Entry>[];
    final self = deviceId;
    final name = author;
    final own = <String, bool>{};
    final histories = <String, List<Entry>>{};
    var drafted = 0;
    final out = <Entry>[];
    for (final set in sortedPendingSets()) {
      if (!set.shown && !(ai && set.kind == aiTaskPendingKind)) continue;
      final ids = {for (final r in set.received) r.entry.id};
      bool givesWay(String entity, String field, int mark) => PendingChanges(
        this,
      ).givesWay(entity, field, mark, ids: ids, own: own, histories: histories);
      for (final change in set.changes) {
        switch (change) {
          case PendingDraft():
            if (givesWay(change.entity, change.field, change.mark)) continue;
            drafted++;
            out.add(
              Entry(
                seq: 0,
                device: self,
                dseq: -drafted,
                entity: change.entity,
                field: change.field,
                value: change.value,
                date: change.effectiveDate,
                author: name,
                recorded: change.made,
              ),
            );
          case PendingEntry(:final entry):
            if (entry.applies &&
                !holds(entry.device, entry.dseq) &&
                !givesWay(entry.entity, entry.field, change.mark)) {
              out.add(entry);
            }
        }
      }
    }
    return out;
  });

  /// What the roles allow with the shown pending sets on top of the log:
  /// what the reads leave out, nothing else.
  JudgedLog get _displayJudged {
    final shown = _shown;
    if (shown.isEmpty) return judged;
    JudgedLog judge() =>
        !shown.any((e) => e.field.startsWith('role:')) &&
            identical(judged, JudgedLog.none)
        ? JudgedLog.none
        : judgeLog([
            ..._entries('SELECT * FROM entries WHERE $_applied ORDER BY seq'),
            ...shown,
          ]);
    return _aiSeesDrafts
        ? _shownJudgedAi ??= judge()
        : _shownJudged ??= judge();
  }

  /// [a] against [b] by their UTF-8 bytes, as SQLite orders text.
  static int _compareBytes(String a, String b) {
    final x = utf8.encode(a);
    final y = utf8.encode(b);
    for (var i = 0; i < x.length && i < y.length; i++) {
      if (x[i] != y[i]) return x[i] - y[i];
    }
    return x.length - y.length;
  }

  // ------------------------------------------------------------ refusals

  static const _refusedPrefix = 'refused:';

  /// Which entries of each of a blocked person's Devices were refused
  /// (ADR 0021), by device: a local setting of this Device, since each of
  /// the user's Devices refuses on its own. [RefusalMark.released] once
  /// the person was unblocked, until what was refused is back.
  List<(String, RefusalMark)> refusalMarks() => [
    for (final (key, value) in localSettingsWithPrefix(_refusedPrefix))
      if (RefusalMark.parse(value) case final mark?)
        (key.substring(_refusedPrefix.length), mark),
  ];

  RefusalMark? _refusalMark(String device) =>
      RefusalMark.parse(localSetting('$_refusedPrefix$device') ?? '');

  void _keepRefusalMark(String device, RefusalMark mark) {
    if (mark.runs.isEmpty) {
      removeLocalSetting('$_refusedPrefix$device');
    } else {
      setLocalSetting('$_refusedPrefix$device', mark.encode());
    }
  }

  /// Notes that the entry ([device], [dseq]) was refused, its entity
  /// lying in [scope] (an Area, or [personalScope]'s name): the mark of
  /// [device] takes it in, and counts as refusing again.
  void noteRefused(String device, int dseq, String scope) {
    final held = _refusalMark(device);
    final mark = (held ?? const RefusalMark(runs: [])).adding(dseq, scope);
    if (held != null && held.encode() == mark.encode()) return;
    _keepRefusalMark(device, mark);
  }

  /// Lets [device]'s mark go: what it refused is wanted again, until it
  /// is all back ([dropFilledRefusals]). Returns whether it was refusing.
  bool releaseRefusals(String device) {
    final held = _refusalMark(device);
    if (held == null || held.released) return false;
    _keepRefusalMark(device, RefusalMark(runs: held.runs, released: true));
    return true;
  }

  /// Makes [device]'s released mark refuse again.
  void holdRefusals(String device) {
    final held = _refusalMark(device);
    if (held == null || !held.released) return;
    _keepRefusalMark(device, RefusalMark(runs: held.runs));
  }

  /// Forgets, of every released mark, the runs that are back and those
  /// that cannot come back: lying in no Shared Area this Device holds a
  /// role in now. A mark with nothing left goes.
  void dropFilledRefusals() {
    for (final (device, mark) in refusalMarks()) {
      if (!mark.released) continue;
      final left = [
        for (final run in mark.runs)
          if (_wants(run) && _firstMissing(device, run.from, run.to) != null)
            run,
      ];
      if (left.length == mark.runs.length) continue;
      _keepRefusalMark(device, RefusalMark(runs: left, released: true));
    }
  }

  /// Every entry [device] wrote that is held here, by dseq.
  List<Entry> entriesOf(String device) => _entries(
    'SELECT * FROM entries WHERE device = ? ORDER BY dseq',
    [device],
  );

  /// Deletes the entries [dseqs] of [device] from the log: only a block
  /// does (ADR 0021), for what a blocked person wrote. Nothing else ever
  /// leaves the log.
  void deleteEntries(String device, Iterable<int> dseqs) {
    var deleted = 0;
    for (final dseq in dseqs) {
      _db.execute('DELETE FROM entries WHERE device = ? AND dseq = ?', [
        device,
        dseq,
      ]);
      deleted += _db.updatedRows;
    }
    if (deleted == 0) return;
    // Every connection lets go of the entries it held (obf-1165).
    _db.execute(
      'INSERT INTO local_settings (key, value) VALUES (?, ?) '
      "ON CONFLICT(key) DO UPDATE SET value = CAST(value AS INTEGER) + 1",
      [_deletionsKey, '1'],
    );
    _dropHeld();
    _changed();
  }

  /// The entities whose id starts with [prefix], sorted.
  List<String> entitiesWithPrefix(String prefix) {
    final logged = [
      for (final r in _db.select(
        'SELECT DISTINCT entity FROM entries '
        'WHERE $_applied AND substr(entity, 1, ?) = ? ORDER BY entity',
        [prefix.length, prefix],
      ))
        r['entity'] as String,
    ];
    final seen = logged.toSet();
    final pending = [
      for (final e in _shown)
        if (e.entity.startsWith(prefix) && seen.add(e.entity)) e.entity,
    ];
    final all = pending.isEmpty
        ? logged
        : ([...logged, ...pending]..sort(_compareBytes));
    if (!readsForAi) return all;
    return [
      for (final id in all)
        if (!aiHides(id)) id,
    ];
  }

  // ---------------------------------------------------- as the AI sees it

  /// How deep the reads are in [forAi], and in a walk inside it that
  /// works out what is hidden ([_seeingAll]), which reads everything.
  var _aiDepth = 0;
  var _aiSeeingAll = 0;

  /// The marks, read once per [forAi], and what was found hidden so far.
  Set<String>? _aiMarks;
  final _aiHidden = <String, bool>{};

  /// Runs [body] as the AI sees the store (#267, ADR 0049, ADR 0063):
  /// every read leaves out what is Hidden from AI, as if it had never
  /// been, and nothing worked out from the reads is kept or taken from
  /// what was kept ([workedOut]). Every tool of Ask runs so
  /// ([AskTools.askTool]), as in the desktop core's `Store::for_ai`. The
  /// marks are read once per scope. [body] runs at once and to its end:
  /// what it leaves for later, such as a future, reads everything again.
  T forAi<T>(T Function() body) {
    _aiDepth++;
    try {
      return body();
    } finally {
      _aiDepth--;
      if (_aiDepth == 0) {
        _aiMarks = null;
        _aiHidden.clear();
      }
    }
  }

  /// Runs [body] reading everything inside [forAi]: what works out what
  /// is hidden.
  T _seeingAll<T>(T Function() body) {
    if (_aiDepth == 0) return body();
    _aiSeeingAll++;
    try {
      return body();
    } finally {
      _aiSeeingAll--;
    }
  }

  /// [body] reading everything inside [forAi], as what checks an AI
  /// Task's draft reads (obf-1288).
  @internal
  T seeingAll<T>(T Function() body) => _seeingAll(body);

  /// Whether the reads leave out what is Hidden from AI now ([forAi]).
  @internal
  bool get readsForAi => _aiDepth > 0 && _aiSeeingAll == 0;

  /// Whether the reads leave [entity] out now: inside [forAi], when it is
  /// Hidden from AI ([HiddenFromAi.hiddenFromAiBy]).
  @internal
  bool aiHides(String entity) {
    if (!readsForAi) return false;
    if (_aiHidden[entity] case final held?) return held;
    final marks = _aiMarks ??= _seeingAll<Set<String>>(
      () => hiddenFromAiMarks(),
    );
    if (marks.isEmpty) return false;
    final hidden = _seeingAll(() => hiddenFromAiBy(entity, marks)).isNotEmpty;
    _aiHidden[entity] = hidden;
    return hidden;
  }

  /// [entities] but those the reads leave out now ([aiHides]), each once,
  /// in their order.
  Set<String> _unhidden(Iterable<String> entities) => readsForAi
      ? {
          for (final id in entities)
            if (!aiHides(id)) id,
        }
      : entities.toSet();

  /// How often [history] was read: what a test counts reads by.
  @visibleForTesting
  var historyReads = 0;

  /// How often [loggedHistory] was read, for itself or for [history]:
  /// what a test counts the reads of the log alone by (obf-1069).
  @visibleForTesting
  var loggedReads = 0;

  /// How often an entity's entries were read from the database, not
  /// from what is held ([_entriesHeld]): what a test counts the cache by
  /// (obf-1165).
  @visibleForTesting
  var entryReads = 0;

  /// The entries of each entity in the log that apply, in log order, as
  /// last read (obf-1165, ADR 0057): the judgement of the roles and the
  /// shown pending sets are applied on each read, so only new and
  /// deleted entries make an entity's go. Held until the log's
  /// high-water mark moves, then only the entities written since go;
  /// all of them when entries were deleted ([deleteEntries]) or the
  /// mark went back, as after a rollback.
  final _entriesHeld = <String, List<Entry>>{};
  var _heldMark = -1;
  String? _heldDeletions;

  /// The local setting a deletion from the log counts up in the same
  /// transaction, so every connection to the database sees it.
  static const _deletionsKey = 'log:deletions';

  /// Lets go of what [_entriesHeld] keeps that the log no longer is.
  void _checkHeld() {
    final row = _select(
      'SELECT (SELECT COALESCE(MAX(seq), 0) FROM entries) AS n, '
      '(SELECT value FROM local_settings WHERE key = ?) AS d',
      [_deletionsKey],
    ).first;
    final mark = row['n'] as int;
    final deletions = row['d'] as String?;
    if (mark == _heldMark && deletions == _heldDeletions) return;
    if (_heldMark < 0 || mark < _heldMark || deletions != _heldDeletions) {
      _entriesHeld.clear();
    } else {
      for (final r in _select(
        'SELECT DISTINCT entity FROM entries WHERE seq > ?',
        [_heldMark],
      )) {
        _entriesHeld.remove(r['entity'] as String);
      }
    }
    _heldMark = mark;
    _heldDeletions = deletions;
  }

  /// Forgets every entity's entries held: after a rollback, whose
  /// numbers the log hands out again.
  void _dropHeld() {
    _entriesHeld.clear();
    _heldMark = -1;
  }

  /// The entries of [entity] in the log that apply, in log order, the
  /// judgement not applied: held, or read and then held.
  List<Entry> _loggedEntries(String entity) {
    _checkHeld();
    return _entriesHeld[entity] ??= () {
      entryReads++;
      return List<Entry>.unmodifiable(
        _entries(
          'SELECT * FROM entries WHERE $_applied AND entity = ? ORDER BY seq',
          [entity],
        ),
      );
    }();
  }

  /// Every entry of [entity] that counts, in log order, then those of
  /// the shown pending sets: what no role in a Shared Area allows is left
  /// out, judged with those sets too.
  List<Entry> history(String entity) {
    historyReads++;
    if (aiHides(entity)) return [];
    final shown = _shown;
    if (shown.isEmpty) return loggedHistory(entity);
    final all = [
      ..._loggedEntries(entity),
      for (final e in shown)
        if (e.entity == entity) e,
    ];
    final ignored = _displayJudged.ignored;
    if (ignored.isEmpty) return all;
    return [
      for (final e in all)
        if (!ignored.contains(e.id)) e,
    ];
  }

  /// Every entry of [entity] in the log that counts, in log order, no
  /// pending change among them: what decides where an entity is sealed,
  /// and what the user's own Devices wrote.
  List<Entry> loggedHistory(String entity) {
    loggedReads++;
    if (aiHides(entity)) return [];
    final all = _loggedEntries(entity);
    final ignored = judged.ignored;
    // A list of its own: the caller may change it.
    if (ignored.isEmpty) return [...all];
    return [
      for (final e in all)
        if (!ignored.contains(e.id)) e,
    ];
  }

  /// The value of [field] on [entity] in the log alone, latest wins.
  String? logged(String entity, String field) {
    Entry? held;
    for (final e in loggedHistory(entity)) {
      if (e.field == field && (held == null || _newer(e, held))) held = e;
    }
    return held?.value;
  }

  /// Every entry of [entities] as it is, none left out, by (device,
  /// dseq): what is relayed to another Device, which judges for itself.
  List<Entry> rawHistoryOf(Iterable<String> entities) {
    final ids = entities.toSet();
    return [
      for (final e in _entries('SELECT * FROM entries ORDER BY device, dseq'))
        if (ids.contains(e.entity)) e,
    ];
  }

  _Judgement? _judgement;

  final _workedOut = <Object, Object?>{};
  var _generation = 0;
  var _workedSeq = -1;

  /// What [build] works out from the reads, kept under [key] until what
  /// they show changes: the log, or the shown pending sets. An entry
  /// another store open on the same file wrote, such as the phone's
  /// background sync, counts too, by the log's high-water mark. What it
  /// returns is shared by every caller, so nobody changes it.
  @internal
  T workedOut<T>(Object key, T Function() build) {
    // Inside [forAi] worked out anew and not kept, also what works out
    // what is hidden while the AI sees its drafts (obf-1288).
    if (readsForAi || _aiSeesDrafts) return build();
    final seq = currentSeq();
    if (seq != _workedSeq) {
      _forgetWorkedOut();
      _workedSeq = seq;
    }
    if (_workedOut.containsKey(key)) return _workedOut[key] as T;
    final generation = _generation;
    final value = build();
    // Kept only when nothing changed while it was worked out.
    if (generation == _generation && seq == currentSeq()) {
      _workedOut[key] = value;
    }
    return value;
  }

  /// What [workedOut] keeps under [key] now, without working it out:
  /// null when nothing is kept.
  @internal
  T? workedOutHeld<T>(Object key) =>
      !readsForAi && currentSeq() == _workedSeq ? _workedOut[key] as T? : null;

  void _forgetWorkedOut() {
    _generation++;
    _workedOut.clear();
  }

  /// How often [judged] was worked out from the whole log: what a test
  /// counts it by.
  @visibleForTesting
  var judgedBuilds = 0;

  /// What the roles of the Shared Areas allow (ADR 0013), worked out
  /// from the whole log after every change; nothing to work out while no
  /// Area was ever shared. Inside a batch, this Device's own entries are
  /// judged again only with the entities they can change ([judgedLink]),
  /// so many writes with reads between them work it out once. Pending
  /// Changes never count here: this is what decides who may do what,
  /// what is refused and what is deleted.
  JudgedLog get judged => (_judgement ??= _judge()).log;

  _Judgement _judge() {
    judgedBuilds++;
    if (_db
        .select(
          "SELECT 1 FROM entries WHERE $_applied "
          "AND substr(field, 1, 5) = 'role:' LIMIT 1",
        )
        .isEmpty) {
      return _Judgement(JudgedLog.none, {}, inBatch: _inBatch);
    }
    final entries = _entries(
      'SELECT * FROM entries WHERE $_applied ORDER BY seq',
    );
    final linkedFrom = <String, Set<String>>{};
    for (final e in entries) {
      if (judgedLink(e) case final to?) {
        linkedFrom.putIfAbsent(to, () => {}).add(e.entity);
      }
    }
    return _Judgement(judgeLog(entries), linkedFrom, inBatch: _inBatch);
  }

  /// What is judged with [e] appended to the log [held] judged, [e] this
  /// Device's entry: null when it is worked out from the whole log again. Only a judgement worked out
  /// inside the batch running is carried on, since in it nothing but this
  /// store writes (it holds the write lock) and every other change forgets
  /// it; the batch's end forgets it too. Judged again are the entities
  /// whose entries link to [e]'s entity, on and on, as they can judge
  /// otherwise now, with all they link to, so each is judged as in the
  /// whole log; the rest stays as judged.
  _Judgement? _judgedWith(_Judgement held, Entry e) {
    if (!held.inBatch) return null;
    if (identical(held.log, JudgedLog.none)) {
      // Still nothing to work out, but for the first grant.
      return e.field.startsWith(ShareKeys.rolePrefix) ? null : held;
    }
    final linkedFrom = held.linkedFrom;
    if (judgedLink(e) case final to?) {
      linkedFrom.putIfAbsent(to, () => {}).add(e.entity);
    }
    final changed = {e.entity};
    final linking = [e.entity];
    while (linking.isNotEmpty) {
      for (final from in linkedFrom[linking.removeLast()] ?? const <String>{}) {
        if (changed.add(from)) linking.add(from);
      }
    }
    final read = {...changed};
    final entries = <Entry>[];
    var next = changed.toList();
    while (next.isNotEmpty) {
      final found = [
        for (var i = 0; i < next.length; i += _inChunk)
          ..._entriesOnce(
            'SELECT * FROM entries WHERE $_applied AND entity IN '
            '(${List.filled(min(_inChunk, next.length - i), '?').join(', ')}) '
            'ORDER BY seq',
            next.sublist(i, min(i + _inChunk, next.length)),
          ),
      ];
      entries.addAll(found);
      next = [
        for (final f in found)
          if (judgedLink(f) case final to? when read.add(to)) to,
      ];
    }
    final part = judgeLog(entries);
    final rejudged = {for (final f in entries) f.id};
    return _Judgement(
      JudgedLog(
        {
          for (final id in held.log.ignored)
            if (!rejudged.contains(id)) id,
          ...part.ignored,
        },
        {
          for (final MapEntry(:key, :value) in held.log.areas.entries)
            if (!read.contains(key)) key: value,
          ...part.areas,
        },
      ),
      linkedFrom,
      inBatch: true,
    );
  }

  /// Every entry, in log order, those of a later structure too: what a
  /// Backup carries.
  List<Entry> allEntries() => _entries('SELECT * FROM entries ORDER BY seq');

  /// The current value of [field] on [entity] — latest wins.
  String? current(String entity, String field) => currentFields(entity)[field];

  /// The current value of every field on [entity] — latest wins.
  Map<String, String?> currentFields(String entity) =>
      latestFields(history(entity));

  /// What [currentFields] gives for each of [entities], read in one
  /// query rather than one per entity (#204); those without an entry
  /// that counts are left out. It counts as one [history] read.
  Map<String, Map<String, String?>> currentFieldsOf(
    Iterable<String> entities,
  ) => {
    for (final MapEntry(key: id, value: history) in historiesOf(
      entities,
    ).entries)
      id: latestFields(history),
  };

  /// The current value of every field in [history], one entity's entries
  /// as [history] gives them: what [currentFields] makes of them.
  static Map<String, String?> latestFields(Iterable<Entry> history) {
    final latest = <String, Entry>{};
    for (final e in history) {
      final held = latest[e.field];
      if (held == null || _newer(e, held)) latest[e.field] = e;
    }
    return {
      for (final MapEntry(:key, :value) in latest.entries) key: value.value,
    };
  }

  /// What [history] gives for each of [entities], read in one query per
  /// few hundred rather than one each (obf-1069); those without an entry
  /// that counts are left out. It counts as one [history] read.
  Map<String, List<Entry>> historiesOf(Iterable<String> entities) {
    final ids = _unhidden(entities);
    if (ids.isEmpty) return {};
    historyReads++;
    final shown = _shown;
    final ignored = shown.isEmpty ? judged.ignored : _displayJudged.ignored;
    return _grouped([
      ..._loggedOf(ids),
      for (final e in shown)
        if (ids.contains(e.entity)) e,
    ], ignored);
  }

  /// What [loggedHistory] gives for each of [entities], read in one query
  /// per few hundred rather than one each (obf-1069); those without an
  /// entry that counts are left out. It counts as one [loggedHistory]
  /// read.
  Map<String, List<Entry>> loggedHistoriesOf(Iterable<String> entities) {
    final ids = _unhidden(entities);
    if (ids.isEmpty) return {};
    loggedReads++;
    return _grouped(_loggedOf(ids), judged.ignored);
  }

  /// [historiesOf] with only the entries of [fields], for what reads a
  /// field or two of many entities (obf-1069). It counts as one
  /// [history] read.
  @internal
  Map<String, List<Entry>> historiesFieldsOf(
    Iterable<String> entities,
    Set<String> fields,
  ) {
    final ids = _unhidden(entities);
    if (ids.isEmpty || fields.isEmpty) return {};
    historyReads++;
    final shown = _shown;
    final ignored = shown.isEmpty ? judged.ignored : _displayJudged.ignored;
    return _grouped([
      ..._loggedFields(ids, fields),
      for (final e in shown)
        if (ids.contains(e.entity) && fields.contains(e.field)) e,
    ], ignored);
  }

  /// [loggedHistoriesOf] with only the entries of [fields], for what
  /// reads a field or two of many entities (obf-1069). It counts as one
  /// [loggedHistory] read.
  @internal
  Map<String, List<Entry>> loggedFieldsOf(
    Iterable<String> entities,
    Set<String> fields,
  ) {
    final ids = _unhidden(entities);
    if (ids.isEmpty || fields.isEmpty) return {};
    loggedReads++;
    return _grouped(_loggedFields(ids, fields), judged.ignored);
  }

  /// The entries of [fields] of [ids] in the log, each entity's in log
  /// order: from what is held, and for the rest read without holding
  /// them, since only some fields are read.
  List<Entry> _loggedFields(Set<String> ids, Set<String> fields) {
    _checkHeld();
    final out = <Entry>[];
    final rest = <String>[];
    for (final id in ids) {
      if (_entriesHeld[id] case final held?) {
        out.addAll(held.where((e) => fields.contains(e.field)));
      } else {
        rest.add(id);
      }
    }
    final names = List.filled(fields.length, '?').join(', ');
    for (var i = 0; i < rest.length; i += _inChunk) {
      out.addAll(
        _entriesOnce(
          'SELECT * FROM entries WHERE $_applied AND field IN ($names) '
          'AND entity IN '
          '(${List.filled(min(_inChunk, rest.length - i), '?').join(', ')}) '
          'ORDER BY seq',
          [...fields, ...rest.sublist(i, min(i + _inChunk, rest.length))],
        ),
      );
    }
    return out;
  }

  /// The entries of [ids] in the log, each entity's in log order: from
  /// what is held, the rest read in a query per few hundred and held.
  List<Entry> _loggedOf(Set<String> ids) {
    _checkHeld();
    final rest = [
      for (final id in ids)
        if (!_entriesHeld.containsKey(id)) id,
    ];
    if (rest.isNotEmpty) {
      entryReads++;
      final read = <String, List<Entry>>{for (final id in rest) id: []};
      for (var i = 0; i < rest.length; i += _inChunk) {
        for (final e in _entriesOnce(
          'SELECT * FROM entries WHERE $_applied AND entity IN '
          '(${List.filled(min(_inChunk, rest.length - i), '?').join(', ')}) '
          'ORDER BY seq',
          rest.sublist(i, min(i + _inChunk, rest.length)),
        )) {
          read[e.entity]?.add(e);
        }
      }
      for (final MapEntry(:key, :value) in read.entries) {
        _entriesHeld[key] = List<Entry>.unmodifiable(value);
      }
    }
    return [for (final id in ids) ...?_entriesHeld[id]];
  }

  /// [all] by entity, in their order, but those [ignored].
  static Map<String, List<Entry>> _grouped(
    List<Entry> all,
    Set<String> ignored,
  ) {
    final by = <String, List<Entry>>{};
    for (final e in all) {
      if (ignored.contains(e.id)) continue;
      (by[e.entity] ??= []).add(e);
    }
    return by;
  }

  /// How many entities one query of [currentFieldsOf] names, well under
  /// SQLite's limit of bound values.
  static const _inChunk = 500;

  /// Entities whose current `$type` is [type].
  List<String> entitiesOfType(String type) {
    final ever = _everOfType(type);
    final now = _typesOf(ever);
    return [
      for (final id in ever)
        if (now[id] == type) id,
    ];
  }

  /// The current `$type` of each of [entities], as [current] gives it,
  /// read from their `$type` entries alone in one query rather than one
  /// history per entity (obf-1069); those without one that counts are
  /// left out. It counts as one [history] read.
  Map<String, String?> _typesOf(Set<String> among) {
    final entities = _unhidden(among);
    if (entities.isEmpty) return {};
    historyReads++;
    final list = entities.toList();
    final shown = _shown;
    final all = [
      for (var i = 0; i < list.length; i += _inChunk)
        ..._entriesOnce(
          "SELECT * FROM entries WHERE $_applied AND field = '\$type' "
          'AND entity IN '
          '(${List.filled(min(_inChunk, list.length - i), '?').join(', ')}) '
          'ORDER BY seq',
          list.sublist(i, min(i + _inChunk, list.length)),
        ),
      for (final e in shown)
        if (e.field == r'$type' && entities.contains(e.entity)) e,
    ];
    final ignored = shown.isEmpty ? judged.ignored : _displayJudged.ignored;
    final latest = <String, Entry>{};
    for (final e in all) {
      if (ignored.contains(e.id)) continue;
      final held = latest[e.entity];
      if (held == null || _newer(e, held)) latest[e.entity] = e;
    }
    return {
      for (final MapEntry(:key, :value) in latest.entries) key: value.value,
    };
  }

  /// What [currentFields] gives for each entity whose current `$type` is
  /// [type], read in one [currentFieldsOf] query rather than one per
  /// entity (#216).
  Map<String, Map<String, String?>> currentFieldsOfType(String type) => {
    for (final MapEntry(key: id, value: fields) in currentFieldsOf(
      _everOfType(type),
    ).entries)
      if (fields[r'$type'] == type) id: fields,
  };

  /// Entities whose `$type` was [type] at some time, the shown pending
  /// sets included, in the order [entitiesOfType] keeps: for a list of
  /// some of them in that order (ADR 0048).
  @internal
  Set<String> everOfType(String type) => _everOfType(type);

  /// The entities the shown pending sets change: what the search index
  /// does not hold, read as they are on each search (ADR 0048).
  @internal
  Set<String> get shownEntities => {for (final e in _shown) e.entity};

  /// The database, for the search index's own tables beside the log
  /// (ADR 0048) and the AXT library's state (ADR 0084); nothing else
  /// reads or writes through it.
  @internal
  Database get database => _db;

  /// Entities whose `$type` was [type] at some time, the shown pending
  /// sets included.
  Set<String> _everOfType(String type) {
    final ever = everWith(r'$type', type);
    return readsForAi ? _unhidden(ever) : ever;
  }

  /// Entities whose [field] held [value] at some time, the shown pending
  /// sets included, in the order [entitiesOfType] keeps: those that may
  /// hold it now, found without reading every entity (#339).
  @internal
  Set<String> everWith(String field, String value) {
    // A `$type` named in the query, as the index of the types holds it
    // (obf-1069), which a bound field cannot use.
    final (named, args) = field == r'$type'
        ? (r"field = '$type'", [value])
        : ('field = ?', [field, value]);
    return {
      for (final r in _db.select(
        'SELECT DISTINCT entity FROM entries WHERE $_applied AND $named '
        'AND value = ?',
        args,
      ))
        r['entity'] as String,
      for (final e in _shown)
        if (e.field == field && e.value == value) e.entity,
    };
  }

  /// Latest-wins order: date, then recording time, then device, then
  /// dseq. Sorting a field's entries by it puts the current value last.
  static int latestWins(Entry a, Entry b) {
    final byDate = a.date.compareTo(b.date);
    if (byDate != 0) return byDate;
    final byRecorded = a.recorded.compareTo(b.recorded);
    if (byRecorded != 0) return byRecorded;
    final byDevice = a.device.compareTo(b.device);
    if (byDevice != 0) return byDevice;
    return a.dseq.compareTo(b.dseq);
  }

  static bool _newer(Entry a, Entry b) => latestWins(a, b) > 0;

  /// The entries [sql] selects with [args], its statement kept
  /// ([_select]).
  List<Entry> _entries(String sql, [List<Object?> args = const []]) => [
    for (final r in _select(sql, args)) _entryOf(r),
  ];

  /// The entries [sql] selects with [args], for a text that names a
  /// varying number of values: its statement is not kept.
  List<Entry> _entriesOnce(String sql, List<Object?> args) => [
    for (final r in _db.select(sql, args)) _entryOf(r),
  ];

  static Entry _entryOf(Row r) {
    final dateText = r['date'] as String;
    final recordedText = r['recorded'] as String;
    final date = parseStoredDate(dateText);
    return Entry(
      seq: r['seq'] as int,
      device: r['device'] as String,
      dseq: r['dseq'] as int,
      entity: r['entity'] as String,
      field: r['field'] as String,
      value: r['value'] as String?,
      date: date,
      author: r['author'] as String,
      // Most entries are dated when they were recorded: read once.
      recorded: recordedText == dateText ? date : parseStoredDate(recordedText),
      sig: r['sig'] as String?,
      ctx: r['ctx'] as String?,
    ).withRaw(r['raw'] as String?);
  }

  /// The entries this version applies (ADR 0019): those of a later
  /// structure are only held and passed on, so they count for what is
  /// held (`holds`, the version vector, the deltas) and nothing else.
  static const _applied = '(v IS NULL OR v <= $entryVersion)';

  static final _random = Random.secure();

  static String _randomId() =>
      hex(List.generate(16, (_) => _random.nextInt(256)));

  /// Makes the ids of new entities: random, unless the fixture generator
  /// hands in a counter so its logs come out the same on every run.
  static String Function() idMaker = _randomId;

  /// A fresh id for a new entity.
  static String newId() => idMaker();
}

/// The dseqs [from] to [to] of one Device, all refused, whose entities
/// lay in [scope]: an Area, or `personal`.
class RefusedRun {
  final int from;
  final int to;
  final String scope;

  const RefusedRun(this.from, this.to, this.scope);
}

/// Which entries of a blocked person's Device were refused here (ADR
/// 0021): the [runs] of dseqs, by the scope their entities lay in, and
/// whether the person was unblocked since, so those entries are wanted
/// again.
class RefusalMark {
  final List<RefusedRun> runs;
  final bool released;

  const RefusalMark({required this.runs, this.released = false});

  /// The newest dseq refused; 0 for none.
  int get high => runs.fold(0, (m, r) => r.to > m ? r.to : m);

  /// This mark refusing again, with [dseq] of [scope] among its runs.
  RefusalMark adding(int dseq, String scope) {
    final scopes = <int, String>{
      for (final run in runs)
        for (var n = run.from; n <= run.to; n++) n: run.scope,
    };
    scopes[dseq] = scope;
    final sorted = scopes.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final next = <RefusedRun>[];
    for (final MapEntry(key: n, value: scope) in sorted) {
      final last = next.isEmpty ? null : next.last;
      if (last != null && last.to == n - 1 && last.scope == scope) {
        next[next.length - 1] = RefusedRun(last.from, n, scope);
      } else {
        next.add(RefusedRun(n, n, scope));
      }
    }
    return RefusalMark(runs: next);
  }

  /// Keys sorted, no spaces, as both cores keep it.
  String encode() => jsonEncode({
    if (released) 'released': true,
    'runs': [
      for (final r in runs) {'from': r.from, 'scope': r.scope, 'to': r.to},
    ],
  });

  /// The mark [text] holds; null when it is none.
  static RefusalMark? parse(String text) {
    try {
      final json = jsonDecode(text);
      if (json case {'runs': final List<Object?> list}) {
        final runs = <RefusedRun>[];
        for (final r in list) {
          if (r
              case {
                'from': final int from,
                'scope': final String scope,
                'to': final int to,
              }
              when from >= 1 && to >= from) {
            runs.add(RefusedRun(from, to, scope));
          } else {
            return null;
          }
        }
        return RefusalMark(runs: runs, released: json['released'] == true);
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// Whether a local setting's [value] is JSON a later version of the app
/// wrote (ADR 0034): an object whose `v` is there and not the whole
/// number 1, or a list holding one; this version writes neither. Every
/// other value, JSON or not, is this version's.
bool laterSetting(String value) {
  final Object? json;
  try {
    json = jsonDecode(value);
  } on FormatException {
    return false;
  }
  bool later(Object? o) =>
      o is Map && o.containsKey('v') && !(o['v'] is int && o['v'] == 1);
  return later(json) || (json is List && json.any(later));
}

/// The instant [text] holds, as [DateTime.parse] reads it. What the log
/// keeps, a UTC time as `toIso8601String` writes it
/// (`2026-11-22T10:00:00.000Z`, microseconds only when there are any),
/// is read by its positions: parsing it was a third of a read (obf-1069).
/// Every other form goes to [DateTime.parse] itself.
@visibleForTesting
DateTime parseStoredDate(String text) {
  final length = text.length;
  if ((length != 24 && length != 27) ||
      text.codeUnitAt(length - 1) != 0x5A || // Z
      text.codeUnitAt(4) != 0x2D || // -
      text.codeUnitAt(7) != 0x2D ||
      text.codeUnitAt(10) != 0x54 || // T
      text.codeUnitAt(13) != 0x3A || // :
      text.codeUnitAt(16) != 0x3A ||
      text.codeUnitAt(19) != 0x2E) {
    return DateTime.parse(text);
  }
  var bad = false;
  int digits(int from, int count) {
    var n = 0;
    for (var i = from; i < from + count; i++) {
      final d = text.codeUnitAt(i) - 0x30;
      if (d < 0 || d > 9) bad = true;
      n = n * 10 + d;
    }
    return n;
  }

  final at = DateTime.utc(
    digits(0, 4),
    digits(5, 2),
    digits(8, 2),
    digits(11, 2),
    digits(14, 2),
    digits(17, 2),
    digits(20, 3),
    length == 27 ? digits(23, 3) : 0,
  );
  return bad ? DateTime.parse(text) : at;
}

/// What [Store.judged] holds: the judgement, which entities link to
/// each ([judgedLink]), and whether it was worked out inside the batch
/// running.
class _Judgement {
  final JudgedLog log;

  /// The entities whose entries link to each one, by the one linked to.
  final Map<String, Set<String>> linkedFrom;

  final bool inBatch;

  _Judgement(this.log, this.linkedFrom, {required this.inBatch});
}
