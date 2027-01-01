import 'dates.dart';

import 'dart:async';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_links.dart';
import 'attachment_views.dart';
import 'failure_dialog.dart';
import 'l10n.dart';
import 'look.dart';
import 'note_card.dart';
import 'page_bar.dart';
import 'pairing_platform.dart';
import 'photo_platform.dart';
import 'pictograms.dart';
import 'place_names.dart';
import 'routine_editor_screen.dart' show deviceWallClock;
import 'system_bars.dart';
import 'tap_mark.dart';
import 'voice_platform.dart';

/// How a Legacy space is named (CONTEXT.md, "Legacy space"): "Legacy of"
/// and the person's name, as their own Profile in the Backup had it.
String legacySpaceTitle(AppLocalizations t, String name) =>
    t.legacySpaceName(name.isEmpty ? t.profileNoName : name);

/// Opens a Legacy copy held here (obf-1202, ADR 0066): the key of the
/// Legacy Sheet [person] gave, typed or scanned from its QR code with
/// the camera app or from a picture, opens it into a space of its own
/// in [spacesDir]. Pops that [LegacySpace]; a key that is none, or one
/// that does not open the copy on this Device, is said under the field,
/// anything else at the top.
class LegacyOpenScreen extends StatefulWidget {
  final Store store;
  final HeldLegacy held;
  final String person;
  final String spacesDir;

  const LegacyOpenScreen({
    super.key,
    required this.store,
    required this.held,
    required this.person,
    required this.spacesDir,
  });

  @override
  State<LegacyOpenScreen> createState() => _LegacyOpenScreenState();
}

class _LegacyOpenScreenState extends State<LegacyOpenScreen> {
  final _key = TextEditingController();
  var _busy = false;

  /// What is wrong with the key, under the field until it changes.
  String? _problem;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  /// Reads the key in the QR code of a photo taken with the camera, or
  /// with [camera] off of a picture the user picks, and opens with it.
  Future<void> _scan({required bool camera}) async {
    final t = context.t;
    final photos = PhotoScope.of(context);
    final pairing = PairingScope.of(context);
    final picture = camera
        ? await photos.takePhoto()
        : (await photos.pickPhotos()).firstOrNull;
    if (!mounted || picture == null) return;
    setState(() => _busy = true);
    final text = await pairing.readQr(picture);
    if (!mounted) return;
    setState(() => _busy = false);
    if (text == null || decodeRecoveryCode(text) == null) {
      setState(() => _problem = t.legacyOpenNoKey);
      return;
    }
    _key.text = text;
    await _open();
  }

  Future<void> _open({TapWork? tap}) async {
    if (_busy) return;
    final t = context.t;
    final code = _key.text.trim();
    if (decodeRecoveryCode(code) == null) {
      setState(() => _problem = t.legacyOpenNotAKey);
      return;
    }
    setState(() {
      _problem = null;
      _busy = true;
    });
    // Why it did not open, what to do, and the full text.
    (String, String, String)? failure;
    LegacySpace? space;
    try {
      space = await openLegacySpace(
        widget.store,
        widget.held,
        code,
        widget.spacesDir,
      );
    } on BackupException catch (e) {
      if (e.problem == BackupProblem.wrongSecret) {
        tap?.done(failed: true);
        if (mounted) {
          setState(() {
            _busy = false;
            _problem = t.legacyOpenWrong;
          });
        }
        return;
      }
      failure = switch (e.problem) {
        BackupProblem.needsUpdate => (
          t.restoreNeedsUpdate,
          t.updateOpenAgainFix,
          '$e',
        ),
        _ => (t.legacyDamagedCause, t.legacyDamagedFix, '$e'),
      };
    } on Object catch (e) {
      failure = (t.legacyOpenFailedCause, t.nothingLostFix, '$e');
    }
    tap?.done(failed: space == null);
    if (!mounted) return;
    setState(() => _busy = false);
    if (space != null) {
      Navigator.of(context).pop(space);
      return;
    }
    final (cause, fix, details) =
        failure ?? (t.legacyOpenFailedCause, t.nothingLostFix, 'no space');
    announceFailure(
      context,
      t.legacyNotOpened,
      title: t.legacyNotOpenedTitle,
      cause: cause,
      fix: fix,
      details: details,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final photos = PhotoScope.of(context);
    final when = DateFormat.yMMMMd(Localizations.localeOf(context).toString());
    return Scaffold(
      appBar: pageBar(context, title: t.legacyOpenTitle(widget.person)),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 8, 16, 24),
        ),
        children: [
          Text(t.legacyHeldBackup(when.format(widget.held.created.toLocal()))),
          const SizedBox(height: 8),
          Text(t.legacyOpenIntro(widget.person)),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('legacy-open-key'),
            controller: _key,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: t.legacySheetKey,
              border: const OutlineInputBorder(),
              errorText: _problem,
              errorMaxLines: 3,
            ),
            onChanged: (_) {
              if (_problem != null) setState(() => _problem = null);
            },
            onSubmitted: (_) => unawaited(_open()),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (photos.available)
                OutlinedButton.icon(
                  key: const ValueKey('legacy-open-scan'),
                  onPressed: _busy
                      ? null
                      : () => unawaited(_scan(camera: true)),
                  icon: besideWords(context, const Icon(Icons.qr_code_scanner)),
                  label: ActionWords(
                    Icons.qr_code_scanner,
                    Text(t.legacyOpenScan),
                  ),
                ),
              if (photos.pickable)
                OutlinedButton.icon(
                  key: const ValueKey('legacy-open-picture'),
                  onPressed: _busy
                      ? null
                      : () => unawaited(_scan(camera: false)),
                  icon: besideWords(context, const Icon(Icons.image_outlined)),
                  label: ActionWords(
                    Icons.image_outlined,
                    Text(t.loginCodePicture),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: _busy
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Flexible(child: Text(t.legacyOpening)),
                    ],
                  )
                : FilledButton(
                    key: const ValueKey('legacy-open-go'),
                    // Its end marks the tap once more (obf-1204).
                    onPressed: () =>
                        unawaited(_open(tap: TapMarks.work(context))),
                    child: ActionWords(
                      Icons.folder_outlined,
                      Text(t.legacyOpen),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// One Area of a space as the page lists it, its Notes counted once.
typedef _ShownArea = ({Area area, int notes});

/// A Legacy space opened here (obf-1202, ADR 0066), browsed on a store
/// of its own beside the user's [own]: a band says nothing here syncs
/// or rings, then each of its Areas with "Show Notes" and "Take over
/// into my Notes", and its Unsorted Notes to read. Its store is opened
/// here and closed when the page goes; it is handed to nothing but these
/// pages, so no alarm, widget, sync or calendar of the app reads it.
///
/// The space is read here, not changed: its Notes show as cards, with
/// their photos, recordings and files read from the space. An Area taken
/// over becomes the user's own, to change as any.
class LegacySpaceScreen extends StatefulWidget {
  final Store own;
  final LegacySpace space;

  /// The person's name, as the Legacy Contacts page shows it.
  final String name;

  const LegacySpaceScreen({
    super.key,
    required this.own,
    required this.space,
    required this.name,
  });

  @override
  State<LegacySpaceScreen> createState() => _LegacySpaceScreenState();
}

class _LegacySpaceScreenState extends State<LegacySpaceScreen> {
  Store? _store;
  Object? _notOpened;
  Playback? _playback;
  var _areas = <_ShownArea>[];
  var _unsorted = <Note>[];
  var _loaded = false;
  var _taking = false;

  @override
  void initState() {
    super.initState();
    try {
      _store = openLegacySpaceStore(widget.space, clock: widget.own.clock);
    } on Object catch (e) {
      _notOpened = e;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final store = _store;
    if (store == null) {
      // Said at the top, once this page has gone again.
      WidgetsBinding.instance.addPostFrameCallback((_) => _failed());
      return;
    }
    final notes = Notes(store);
    // Its recordings play from the space, not from the user's store.
    _playback = Playback(
      voice: VoiceScope.of(context),
      bytes: notes.recordingBytes,
    );
    _read(store);
  }

  @override
  void dispose() {
    final playback = _playback;
    if (playback != null) {
      unawaited(playback.stop());
      playback.dispose();
    }
    _store?.close();
    super.dispose();
  }

  void _failed() {
    if (!mounted) return;
    final t = context.t;
    announceFailure(
      context,
      t.legacyNotOpened,
      title: t.legacyNotOpenedTitle,
      cause: t.legacySpaceUnreadable,
      fix: t.legacySpaceUnreadableFix,
      details: '${_notOpened ?? 'no store'}',
    );
    Navigator.of(context).pop();
  }

  void _read(Store store) {
    final notes = Notes(store);
    _areas = [
      for (final area in Places(store).areas())
        (area: area, notes: notes.countInside(area.id)),
    ];
    _unsorted = notes.unsorted();
  }

  /// [child] with the photos, recordings and files of its cards read from
  /// the space [store], and its app links going nowhere. A photo opened
  /// full screen is a page of the app's own, which reads the user's
  /// store: it shows as missing there.
  Widget _scoped(BuildContext context, Store store, Widget child) {
    final notes = Notes(store);
    return PhotoScope(
      photos: PhotoScope.of(context),
      bytes: notes.photoBytes,
      child: AttachmentScope(
        notes: notes,
        child: VoiceScope(
          voice: VoiceScope.of(context),
          playback: _playback,
          // A link in their text would open the user's own Notes.
          child: AppLinkScope(
            onOpen: (context, _) async => announceNotAvailable(context),
            child: child,
          ),
        ),
      ),
    );
  }

  Future<void> _show(Store store, String title, List<Note> notes) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _scoped(
          context,
          store,
          _LegacyNotesScreen(store: store, title: title, notes: notes),
        ),
      ),
    );
    // Its recordings play only on that page, where they are stopped too.
    final playback = _playback;
    if (mounted && playback != null) unawaited(playback.stop());
  }

  /// Copies [area] into the user's own Notes as a new Area, its Routines,
  /// Reminders and Frogs left in the space; says so at the top.
  void _takeOver(Store store, Area area) {
    if (_taking) return;
    final t = context.t;
    setState(() => _taking = true);
    try {
      final added = takeOverArea(
        widget.own,
        store,
        area.id,
        wallClock: deviceWallClock,
        suffix: t.legacySuffix,
        noArea: t.legacyNoArea,
      );
      AnnouncementsScope.of(context)?.announce(t.legacyTakenOver(added.notes));
    } on Object catch (e) {
      announceFailure(
        context,
        t.legacyNotTakenOver,
        title: t.legacyNotTakenOverTitle,
        cause: t.legacyNotTakenOverCause,
        fix: t.nothingLostFix,
        details: '$e',
      );
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  Widget _place(
    BuildContext context, {
    required Key key,
    required String title,
    required int count,
    required VoidCallback onShow,
    VoidCallback? onTakeOver,
    Key? takeOverKey,
    Key? showKey,
  }) {
    final t = context.t;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Embossed(
        key: key,
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(t.legacyAreaNotes(count)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: showKey,
                      onPressed: count == 0 ? null : onShow,
                      icon: besideWords(
                        context,
                        const Icon(Icons.library_books_outlined),
                      ),
                      label: ActionWords(
                        Icons.library_books_outlined,
                        Text(t.legacyShowNotes),
                      ),
                    ),
                    if (onTakeOver != null)
                      OutlinedButton.icon(
                        key: takeOverKey,
                        onPressed: _taking ? null : onTakeOver,
                        icon: besideWords(
                          context,
                          const Icon(Icons.assignment_returned_outlined),
                        ),
                        label: ActionWords(
                          Icons.assignment_returned_outlined,
                          Text(t.legacyTakeOver),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final title = legacySpaceTitle(t, widget.name);
    final store = _store;
    return Scaffold(
      appBar: pageBar(context, title: title),
      body: store == null
          ? const SizedBox.shrink()
          : ListView(
              padding: clearOfSystemBars(
                context,
                const EdgeInsets.fromLTRB(16, 8, 16, 24),
              ),
              children: [
                Embossed(
                  key: const ValueKey('legacy-space-notice'),
                  strong: true,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          Icons.sync_disabled,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            t.legacySpaceBand(title),
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(t.legacySpaceIntro),
                const SizedBox(height: 16),
                if (_areas.isEmpty && _unsorted.isEmpty)
                  Text(t.legacySpaceEmpty),
                for (final (:area, :notes) in _areas)
                  _place(
                    context,
                    key: ValueKey('legacy-area-${area.id}'),
                    showKey: ValueKey('legacy-area-show-${area.id}'),
                    takeOverKey: ValueKey('legacy-area-take-${area.id}'),
                    title: areaName(t, area),
                    count: notes,
                    onShow: () => unawaited(
                      _show(
                        store,
                        areaName(t, area),
                        Notes(store).inside(area.id),
                      ),
                    ),
                    onTakeOver: () => _takeOver(store, area),
                  ),
                if (_unsorted.isNotEmpty)
                  _place(
                    context,
                    key: const ValueKey('legacy-unsorted'),
                    showKey: const ValueKey('legacy-unsorted-show'),
                    title: t.unsorted,
                    count: _unsorted.length,
                    onShow: () =>
                        unawaited(_show(store, t.unsorted, _unsorted)),
                  ),
              ],
            ),
    );
  }
}

/// The Notes of one Area of a Legacy space, or its Unsorted ones, as
/// cards to read: a tap shows a card in full and back. Nothing on them
/// changes the space or reaches the user's own Notes.
class _LegacyNotesScreen extends StatefulWidget {
  final Store store;
  final String title;
  final List<Note> notes;

  const _LegacyNotesScreen({
    required this.store,
    required this.title,
    required this.notes,
  });

  @override
  State<_LegacyNotesScreen> createState() => _LegacyNotesScreenState();
}

class _LegacyNotesScreenState extends State<_LegacyNotesScreen> {
  late final List<PlacedNote> _placed;
  late final Notes _notes;
  late final NoteKinds _kinds;
  final _full = <String>{};

  @override
  void initState() {
    super.initState();
    // Read once, never while building.
    _placed = placeNotes(Places(widget.store), widget.notes);
    _notes = Notes(widget.store);
    _kinds = NoteKinds(widget.store);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final when = numericDate(Localizations.localeOf(context).toString())
        .add_Hm();
    return Scaffold(
      appBar: pageBar(context, title: widget.title),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.fromLTRB(16, 8, 16, 24),
        ),
        children: [
          Text(t.legacyNotesReadOnly),
          const SizedBox(height: 16),
          for (final placed in _placed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: NoteCard(
                key: ValueKey('legacy-note-${placed.note.id}'),
                note: placed.note,
                when: when,
                area: placed.area,
                topic: placed.topic,
                author: placed.author,
                full: _full.contains(placed.note.id),
                sections: () => _notes.sections(placed.note.id),
                kind: () => _kinds.of(placed.note.id),
                onTap: () => setState(() {
                  final id = placed.note.id;
                  if (!_full.remove(id)) _full.add(id);
                }),
              ),
            ),
        ],
      ),
    );
  }
}

/// Whether [space] is the one opened from [held]: the same person's
/// copy, of the same Backup.
bool legacySpaceOf(LegacySpace space, HeldLegacy held) =>
    space.owner == held.owner && space.created.isAtSameMomentAs(held.created);

/// Where the Legacy spaces lie, beside [heldDir]; null where it cannot
/// be made.
String? legacySpacesBeside(String heldDir) {
  try {
    return legacySpacesIn(Directory(heldDir).parent.path);
  } on FileSystemException {
    return null;
  }
}
