import 'dates.dart';

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'agenda_focus.dart';
import 'agenda_reader.dart';
import 'agenda_screen.dart';
import 'alarm_platform.dart';
import 'alarm_sync.dart';
import 'announcements.dart';
import 'app_links.dart';
import 'attachment_reader.dart';
import 'attachment_views.dart';
import 'autofill_platform.dart';
import 'passkey_platform.dart';
import 'axt_open_screen.dart' show isAxtFile;
import 'app_lock.dart';
import 'ask_bot.dart';
import 'appointments.dart';
import 'area_deletion.dart';
import 'areas_screen.dart';
import 'big_screen.dart';
import 'auto_sync.dart';
import 'browser.dart';
import 'bundle_platform.dart';
import 'conflicts_screen.dart';
import 'dashboard_screen.dart';
import 'calendar_mirror.dart';
import 'calendar_platform.dart';
import 'contacts_platform.dart';
import 'capture_fan.dart';
import 'capture_requests.dart';
import 'capture_screen.dart';
import 'context_platform.dart';
import 'drafts.dart';
import 'file_platform.dart';
import 'failure_dialog.dart';
import 'first_start_screen.dart';
import 'folder_platform.dart';
import 'frame_times.dart';
import 'help_notes.dart';
import 'home_shortcuts.dart';
import 'home_pages.dart';
import 'host_screen.dart';
import 'import_run.dart';
import 'l10n.dart';
import 'linked_from_reader.dart';
import 'location.dart';
import 'lock_platform.dart';
import 'lock_screen.dart';
import 'mail_fetch.dart';
import 'login_view.dart' show offerPasswordsArea;
import 'look.dart';
import 'notification_taps.dart';
import 'nudge_screen.dart';
import 'occurrence_answers.dart';
import 'ocr_platform.dart';
import 'pairing_platform.dart';
import 'person_screen.dart';
import 'place_names.dart';
import 'photo_platform.dart';
import 'profile.dart';
import 'print_platform.dart';
import 'playing_bar.dart';
import 'profile_platform.dart';
import 'question_mark_background.dart';
import 'restore_screen.dart';
import 'ring_screen.dart';
import 'running.dart';
import 'session_view.dart';
import 'routine_editor_screen.dart';
import 'run_over.dart';
import 'secrets_platform.dart';
import 'sent_item_screen.dart';
import 'setup_screen.dart';
import 'speech_model_screen.dart';
import 'speech_offer_screen.dart';
import 'speech_platform.dart';
import 'spotlight.dart';
import 'tap_mark.dart';
import 'starter_set_screen.dart';
import 'sync_platform.dart';
import 'sync_runner.dart';
import 'sync_screen.dart';
import 'tally_entry_screen.dart';
import 'text_marks_view.dart';
import 'trash_emptying.dart';
import 'voice_platform.dart';

/// Stops what a run of the app does on its own, apart from its screens:
/// the automatic sync, the alarms' and the calendar mirror's timers, the
/// readers in the background and the App Lock. The crash guard's Restart
/// stops the run that crashed before it closes the store, as the screens
/// of that run may never be taken down (obf-1059).
class RunStop {
  VoidCallback? _stop;

  /// Stops the run that started last, once; nothing without one.
  void stop() {
    final stop = _stop;
    _stop = null;
    stop?.call();
  }
}

class OldBrainFixApp extends StatefulWidget {
  final Store store;

  /// Where the crash guard's Restart stops this run; none in tests that
  /// do not restart.
  final RunStop? runStop;

  /// What the app has to say; the app keeps its own when none is given.
  final Announcements? announcements;

  /// The root navigator, for what is announced before the app runs,
  /// such as the report of a run that died.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Where the Note editor keeps unsaved text; in memory when none is
  /// given.
  final Drafts? drafts;

  /// Where the Device is, for the Capture Context; none when not given.
  final LocationSource location;

  /// The Device's alarm layer; none when not given.
  final AlarmPlatform alarms;

  /// The Device's camera and what other apps share in; none when not
  /// given.
  final PhotoPlatform photos;

  /// The Device's file picker, the system's apps that open a file, and
  /// the PDF reader of the native library (#267); none when not given.
  final FilePlatform files;

  /// Android's print service for Print to Old Brain Fix (#293); none when
  /// not given, as on the iPhone.
  final PrintPlatform printing;

  /// Android's Autofill service for filling Logins into other apps
  /// (obf-1197); none when not given, as on the iPhone.
  final AutofillPlatform autofill;

  /// Android's passkey provider (obf-1198); none when not given, as on
  /// the iPhone.
  final PasskeyPlatform passkeys;

  /// The Device's microphone and playback of voice recordings; none when
  /// not given.
  final VoicePlatform voice;

  /// The calendar and Bluetooth devices for the Capture Context; none
  /// when not given.
  final ContextSource context;

  /// The quick entry points asking for a capture screen; none when not
  /// given.
  final CaptureRequests requests;

  /// A Tally's shortcuts on the home screen (#284); none when not given.
  final HomeShortcuts shortcuts;

  /// Whisper and its model for Transcripts; none when not given.
  final SpeechPlatform speech;

  /// RustO for Photo Texts; none when not given.
  final OcrPlatform ocr;

  /// The calendar app to add to and the apps to share calendar files
  /// with; none when not given.
  final CalendarPlatform calendar;

  /// The phone's contacts, for People in and out (obf-1242); none when
  /// not given.
  final ContactsPlatform contacts;

  /// The Device's calendars to mirror Routines and Reminders into; none
  /// when not given.
  final MirrorPlatform mirror;

  /// How long the calendar mirror waits after a change for more to come.
  final Duration mirrorDelay;

  /// The Device's calendars whose appointments the Agenda shows; none
  /// when not given.
  final AppointmentSource appointments;

  /// Biometrics and the screen lock for the App Lock and the Area Locks;
  /// none when not given, and the PIN unlocks.
  final LockPlatform lock;

  /// The phone's secure storage, for the provider Ask asks (obf-1192);
  /// none when not given, and the provider entered is kept until the app
  /// closes.
  final SecretsPlatform secrets;

  /// Reads the pair code in a photo for Sync; typing it always works.
  final PairingPlatform pairing;

  /// Finds paired Devices on the network and syncs in the background;
  /// none when not given, and paired Devices are tried where they were.
  final SyncPlatform sync;

  /// How an automatic sync is run; tests hand in a fake.
  final PairedJoin autoJoin;

  /// Where the automatic sync's folder rounds and joins run: the app
  /// hands in an isolate of their own (#225); without one, on [store]
  /// with [folders] and [autoJoin].
  final SyncRunner? syncRunner;

  /// Where the Agenda's reads and the alarms' plan run: the app hands in
  /// an isolate of their own (#207); without one, on [store] at once.
  final AgendaReader agendaReader;

  /// Where the links between Notes are worked out: the app hands in an
  /// isolate of their own (obf-1161); without one, on [store] at once.
  final LinkedFromReader linkedFromReader;

  /// Where an Import and deleting an Area run: the app hands in an
  /// isolate of its own (obf-1061, obf-1093); without one, on [store]
  /// with [folders].
  final JobRunner? jobRunner;

  /// Starts this Device's paired host for automatic sync; while none is
  /// given, this Device only joins.
  final StartPairedHost? pairedHost;

  /// Makes the server the Mailbox is fetched from (obf-1323): IMAP over
  /// TLS unless tests hand in a fake. Nothing connects while no Mailbox
  /// with a password is set up.
  final MailServers mailServer;

  /// How the first start joins a Device of one's own and hosts for one;
  /// tests hand in fakes.
  final Join join;
  final StartHosting hosting;

  /// The shared folder to sync through; none when not given.
  final FolderPlatform folders;

  /// Sharing and importing bundle files; none when not given.
  final BundlePlatform bundles;

  /// The phone's name for the own Profile and its picture picker; none
  /// when not given.
  final ProfilePlatform profile;

  /// Where a Backup is written before it goes into its folder; while
  /// none is given, no Backup is written on its own while the app shows.
  final String? workDir;

  /// Where the Legacy copy of each Backup goes and the copies held for
  /// others lie (ADR 0066); none in tests.
  final LegacyDirs? legacy;

  /// The help Notes this version makes (#180) and what they are made
  /// from; none in tests, so no Area "Old Brain Fix" appears there unless
  /// a test hands one in.
  final HelpSetup? help;

  /// Whether the screens explain themselves with Spotlights (obf-1043);
  /// only the app `main.dart` starts, so no test or screenshot meets a
  /// tip unless it switches them on.
  final bool spotlights;

  /// Whether a tap shows its green "!" (obf-1143, obf-1204); only the app
  /// `main.dart` starts, so no test or screenshot shows one unless it
  /// switches them on.
  final bool tapMarks;

  /// Whether a window from [bigScreenWidth] wide takes the desktop's
  /// layout, a sidebar beside the list and the Note as a dialog over it
  /// (obf-1148); only the app `main.dart` starts, so every test and
  /// screenshot keeps the phone's layout unless it switches it on.
  final bool bigScreen;

  /// Whether the app starts on the Dashboard, its start page (obf-1276);
  /// only the app `main.dart` starts, so every test and screenshot
  /// starts on the Agenda it was written for unless it switches it on.
  final bool startOnDashboard;

  const OldBrainFixApp({
    super.key,
    required this.store,
    this.runStop,
    this.announcements,
    this.navigatorKey,
    this.drafts,
    this.location = const NoLocation(),
    this.alarms = const NoAlarms(),
    this.photos = const NoPhotos(),
    this.files = const NoFiles(),
    this.printing = const NoPrinting(),
    this.autofill = const NoAutofill(),
    this.passkeys = const NoPasskeys(),
    this.voice = const NoVoice(),
    this.context = const NoContext(),
    this.requests = const NoCaptureRequests(),
    this.shortcuts = const NoHomeShortcuts(),
    this.speech = const NoSpeech(),
    this.ocr = const NoOcr(),
    this.calendar = const NoCalendar(),
    this.contacts = const NoContacts(),
    this.mirror = const NoMirror(),
    this.mirrorDelay = CalendarMirror.defaultDelay,
    this.appointments = const NoAppointments(),
    this.lock = const NoBiometrics(),
    this.secrets = const NoSecrets(),
    this.pairing = const NoPairing(),
    this.sync = const NoSync(),
    this.autoJoin = quickPairedSync,
    this.syncRunner,
    this.agendaReader = const InlineAgendaReader(),
    this.linkedFromReader = const InlineLinkedFromReader(),
    this.jobRunner,
    this.pairedHost,
    this.mailServer = imapMailServer,
    this.join = lanSync,
    this.hosting = startPairingHost,
    this.folders = const NoFolders(),
    this.bundles = const NoBundles(),
    this.profile = const NoProfilePlatform(),
    this.workDir,
    this.legacy,
    this.help,
    this.spotlights = false,
    this.tapMarks = false,
    this.bigScreen = false,
    this.startOnDashboard = false,
  });

  @override
  State<OldBrainFixApp> createState() => _OldBrainFixAppState();
}

class _OldBrainFixAppState extends State<OldBrainFixApp> {
  final _scroll = ParallaxScroll();
  late var _fatFingers = widget.store.fatFingers;
  late var _pictograms = widget.store.pictograms;
  late var _textSize = widget.store.textSize;

  /// The "!" of the taps (obf-1143, obf-1204) while this Device has them
  /// on, and the ink that shows them.
  late final _tapMarks = TapMarks(
    on: () => TapMarkSwitch.of(widget.store).value,
  );
  late final _tapInk = widget.tapMarks
      ? TapMarkSplashFactory(_tapMarks.show)
      : null;
  late var _light = lookTheme(
    Brightness.light,
    fatFingers: _fatFingers,
    pictograms: _pictograms,
    textSize: _textSize,
    tapMarks: _tapInk,
  );
  late var _dark = lookTheme(
    Brightness.dark,
    fatFingers: _fatFingers,
    pictograms: _pictograms,
    textSize: _textSize,
    tapMarks: _tapInk,
  );

  late final _announcements = widget.announcements ?? Announcements();
  late final _drafts = widget.drafts ?? MemoryDrafts();
  late var _themeMode = themeModeOf(widget.store.themeChoice);
  late final _notes = Notes(widget.store);
  late final _places = Places(widget.store);
  final _trail = BrowserTrail();
  late final _frameTimes = FrameTimesSwitch(widget.store);
  late final AlarmSync _alarms;
  late final _mirror = CalendarMirror(
    store: widget.store,
    platform: widget.mirror,
    delay: widget.mirrorDelay,
  );
  late final _playback = Playback(
    voice: widget.voice,
    bytes: _notes.recordingBytes,
    speed: widget.store.playbackSpeed,
    onSpeed: (speed) => widget.store.playbackSpeed = speed,
  );
  late final _speechModel = SpeechModel(widget.speech, store: widget.store);
  late final _lock = AppLock(store: widget.store, platform: widget.lock);

  /// The provider Ask asks, kept in [OldBrainFixApp.secrets] (obf-1192).
  late final _askBot = AskBotStore(widget.secrets);
  final _routes = RouteStack();
  late final _autoSync = AutoSync(
    store: widget.store,
    platform: widget.sync,
    deviceName: widget.pairing.deviceName,
    join: widget.autoJoin,
    folders: widget.folders,
    workDir: widget.workDir,
    legacy: widget.legacy,
    host: widget.pairedHost,
    runner: widget.syncRunner,
  );
  late final Transcriber _transcriber;
  late final PhotoReader _photoReader;
  late final AttachmentReader _attachmentReader;
  late final _profile = OwnProfileModel(
    store: widget.store,
    platform: widget.profile,
  );
  late final _jobs = widget.jobRunner ?? InlineJobRunner(widget.folders);
  late final _imports = ImportJobs(store: widget.store, runner: _jobs);
  late final _deletions = AreaDeletions(store: widget.store, runner: _jobs);
  late final _emptying = TrashEmptying(store: widget.store, runner: _jobs);

  /// The fetches of the Mailbox while the app runs (obf-1323).
  late final _mail = MailFetcher(
    store: widget.store,
    runner: _jobs,
    server: widget.mailServer,
  );

  /// What the page Running lists (obf-1078), once the readers are made.
  late final _running = Running(
    places: _places,
    sync: _autoSync,
    imports: _imports,
    deletions: _deletions,
    emptying: _emptying,
    transcriber: _transcriber,
    photos: _photoReader,
    files: _attachmentReader,
    model: _speechModel,
    mail: _mail,
  );

  @override
  void initState() {
    super.initState();
    widget.runStop?._stop = _restarted;
    // What has been in the trash for 30 days goes for good, once the
    // first frame shows: it builds every Note in the trash (obf-1090).
    // Texts earlier versions kept beside files go into their Notes then
    // (obf-1234).
    WidgetsBinding.instance.addPostFrameCallback((_) => _purgeTrash());
    _alarms = AlarmSync(
      store: widget.store,
      platform: widget.alarms,
      wallClock: deviceWallClock,
      reader: widget.agendaReader,
    );
    // Transcripts come in the background once the model is checked.
    _transcriber = Transcriber(
      notes: _notes,
      model: _speechModel,
      platform: widget.speech,
    );
    unawaited(_speechModel.check());
    // Photo Texts come in the background too, never holding Capture up.
    _photoReader = PhotoReader(notes: _notes, platform: widget.ocr);
    // And Attachment Texts, the PDFs' scans through the same OCR (#267).
    _attachmentReader = AttachmentReader(
      notes: _notes,
      files: widget.files,
      ocr: widget.ocr,
    );
    // The own Profile from the phone's name, asking nothing; on the first
    // start only once it is past its first screen (ADR 0017), so a Device
    // being added takes the Profile of the user's other Devices.
    if (!_places.starterSetDue) unawaited(_profile.applyDefaults());
    // Before the first start or the help Notes change anything: a Device
    // that ran an earlier version shows only the tips of what is new.
    if (widget.spotlights) {
      seedSpotlights(widget.store, firstStartDue: _places.starterSetDue);
    }
  }

  /// Purges what has been in the trash for 30 days, after the first frame
  /// (obf-1090), and moves the Transcripts, Photo Texts and Attachment
  /// Texts still beside their files into their Notes' texts (obf-1234);
  /// not once the app is gone.
  void _purgeTrash() {
    if (!mounted) return;
    _notes.purgeTrash();
    Routines(widget.store).purgeTrash();
    _notes.moveExtractedTexts(deviceWallClock);
  }

  /// Restart stops this run: its screens, should they stay, read nothing
  /// more either.
  void _restarted() {
    endRun(widget.store);
    _stopWork();
  }

  /// Whether what this run does on its own was stopped, by [dispose] or
  /// by a Restart before it.
  var _stopped = false;

  /// Stops what this run does on its own, once: each part even when one
  /// before it fails, which is then thrown.
  void _stopWork() {
    if (_stopped) return;
    _stopped = true;
    (Object, StackTrace)? failed;
    for (final stop in <VoidCallback>[
      _running.dispose,
      _alarms.dispose,
      _autoSync.dispose,
      _mirror.dispose,
      _playback.dispose,
      _transcriber.dispose,
      _speechModel.dispose,
      _photoReader.dispose,
      _attachmentReader.dispose,
      _lock.dispose,
      _profile.dispose,
      _frameTimes.dispose,
      _imports.dispose,
      _deletions.dispose,
      _emptying.dispose,
      _mail.dispose,
    ]) {
      try {
        stop();
      } on Object catch (e, stack) {
        failed ??= (e, stack);
      }
    }
    if (failed case (final e, final stack)) {
      Error.throwWithStackTrace(e, stack);
    }
  }

  @override
  void dispose() {
    if (widget.runStop?._stop == _restarted) widget.runStop?._stop = null;
    _stopWork();
    _pager.dispose();
    _scroll.dispose();
    _tapMarks.dispose();
    _linkedFrom.dispose();
    if (widget.announcements == null) _announcements.dispose();
    super.dispose();
  }

  /// The Dashboard, the Agenda and the Areas list beside each other
  /// (#258, obf-1276), kept here so an app link to the Agenda shows it
  /// from any page (#261).
  late final _pager = HomePager(
    start: widget.startOnDashboard ? HomePager.dashboard : HomePager.agenda,
  );

  /// What the format bar's "Link to…" picks from (#261).
  Future<LinkTarget?> _pickLink(BuildContext context) =>
      pickLinkTarget(context, _notes, _places);

  /// Where a tapped app link goes (#261, ADR 0046).
  late final _links = AppLinks(
    store: widget.store,
    notes: _notes,
    places: _places,
    trail: _trail,
    alarms: _alarms,
    profile: _profile,
    onThemeChanged: _themeChanged,
    showAgenda: (context) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      _pager.jumpToAgenda();
    },
  );

  /// A tag tapped on a page of its own, such as the editor, opens the
  /// search over every Note for it on top (ADR 0032).
  void _searchTag(BuildContext context, String query) => unawaited(
    Navigator.of(context).push(
      BrowserRoute<void>(
        place: const ShownPlace(PlaceKind.areas),
        builder: (_) => AreasScreen(
          notes: _notes,
          places: _places,
          trail: _trail,
          query: query,
        ),
      ),
    ),
  );

  /// The page on top of the navigator, the big screen's Note dialog
  /// counted as one, other dialogs, popups and menus left out; for the
  /// playing bar (obf-1155).
  Route<dynamic>? _topPage() {
    for (final route in _routes.routes.reversed) {
      if (route is! PopupRoute || route is NoteDialogRoute) return route;
    }
    return null;
  }

  /// Opens the Note [noteId] of the recording playing, from the playing
  /// bar (obf-1155): behind the App Lock after the PIN or biometrics,
  /// in a closed locked Area after its unlock, as an app link does.
  Future<void> _openPlaying(String noteId) async {
    final context = _routes.navigator?.overlay?.context;
    if (context == null) return;
    if (_lock.locked) {
      final title = context.t.unlockApp;
      if (!await confirmOwner(context, _lock, title: title)) return;
      _lock.unlock();
    }
    if (!context.mounted) return;
    await _links.open(context, AppLink(AppLinkKind.note, noteId));
  }

  /// [child] with the green "!" of the taps over it while they
  /// are on (obf-1143).
  Widget _marked(Widget child) => LinkedFromScope(
    linkedFrom: _linkedFrom,
    // Every way to the Sync page pairs as the app was handed (obf-1163).
    child: SyncWaysScope(
      join: widget.join,
      host: widget.hosting,
      child: AskBotScope(
        bot: _askBot,
        child: widget.tapMarks
            ? TapMarkLayer(marks: _tapMarks, child: child)
            : child,
      ),
    ),
  );

  /// The links between Notes the lists and the editor show (obf-1161).
  late final _linkedFrom = LinkedFromCache(
    widget.store,
    widget.linkedFromReader,
  );

  /// [child], the navigator, under the big screen's layout (obf-1148).
  Widget _big(Widget child) => BigScreenScope(
    allowed: widget.bigScreen,
    notes: _notes,
    places: _places,
    trail: _trail,
    pager: _pager,
    child: child,
  );

  /// [child] under the Spotlights' scope while they are on (obf-1043).
  Widget _spotlit(Widget child) => widget.spotlights
      ? SpotlightScope(store: widget.store, child: child)
      : child;

  @override
  Widget build(BuildContext context) {
    // The person's date style (obf-1328) and first day of the week
    // (obf-1376), maybe synced from another of their Devices meanwhile,
    // and how the phone's region writes dates (obf-1377).
    shownDateStyle = widget.store.dateStyle;
    shownRegionDateStyle = phoneRegionDateStyle();
    shownFirstDay = widget.store.firstDay;
    return _app(context);
  }

  Widget _app(BuildContext context) => MaterialApp(
    navigatorKey: widget.navigatorKey,
    onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: _light,
    darkTheme: _dark,
    themeMode: _themeMode,
    navigatorObservers: [_scroll, _routes, spotlightRoutes],
    // Over everything, dialogs and fans included (obf-1143).
    builder: (context, child) => _marked(
      FrameTimesScope(
        frameTimes: _frameTimes,
        child: FrameTimesOverlay(
          frameTimes: _frameTimes,
          child: FatFingersText(
            on: _fatFingers,
            child: QuestionMarkBackground(
              scroll: _scroll,
              // Above any announcement (UI laws, "The playing bar").
              child: PlayingBar(
                playback: _playback,
                lock: _lock,
                notes: _notes,
                page: _topPage,
                onOpen: (noteId) => unawaited(_openPlaying(noteId)),
                child: AnnouncementStrip(
                  announcements: _announcements,
                  child: AnnouncementsScope(
                    announcements: _announcements,
                    child: LocationScope(
                      location: widget.location,
                      child: ContextScope(
                        source: widget.context,
                        child: PhotoScope(
                          photos: widget.photos,
                          bytes: _notes.photoBytes,
                          child: VoiceScope(
                            voice: widget.voice,
                            playback: _playback,
                            child: SpeechScope(
                              model: _speechModel,
                              transcriber: _transcriber,
                              child: PhotoReaderScope(
                                reader: _photoReader,
                                child: FileScope(
                                  files: widget.files,
                                  child: PrintScope(
                                    printing: widget.printing,
                                    child: AttachmentReaderScope(
                                      reader: _attachmentReader,
                                      child: AttachmentScope(
                                        notes: _notes,
                                        child: CalendarScope(
                                          calendar: widget.calendar,
                                          child: CalendarMirrorScope(
                                            mirror: _mirror,
                                            child: AppointmentScope(
                                              source: widget.appointments,
                                              child: DraftsScope(
                                                drafts: _drafts,
                                                child: LockScope(
                                                  lock: _lock,
                                                  child: PairingScope(
                                                    pairing: widget.pairing,
                                                    child: AutoSyncScope(
                                                      sync: _autoSync,
                                                      child: FolderScope(
                                                        folders: widget.folders,
                                                        child: BundleScope(
                                                          bundles:
                                                              widget.bundles,
                                                          child: PersonScope(
                                                            store: widget.store,
                                                            platform:
                                                                widget.profile,
                                                            onChangesSent:
                                                                _alarms.replan,
                                                            child: TagSearchScope(
                                                              onSearch:
                                                                  _searchTag,
                                                              child: AppLinkScope(
                                                                onOpen:
                                                                    _links.open,
                                                                onPick:
                                                                    _pickLink,
                                                                child: AlarmSyncScope(
                                                                  alarms:
                                                                      _alarms,
                                                                  child: HomeShortcutsScope(
                                                                    shortcuts:
                                                                        widget
                                                                            .shortcuts,
                                                                    child: ImportJobsScope(
                                                                      jobs:
                                                                          _imports,
                                                                      child: AreaDeletionsScope(
                                                                        deletions:
                                                                            _deletions,
                                                                        child: TrashEmptyingScope(
                                                                          emptying:
                                                                              _emptying,
                                                                          child: RunningScope(
                                                                            running:
                                                                                _running,
                                                                            child: MailFetchScope(
                                                                              fetcher: _mail,
                                                                              child: _spotlit(
                                                                                _big(
                                                                                  AutofillScope(
                                                                                    autofill: widget.autofill,
                                                                                    child: PasskeyScope(
                                                                                      passkeys: widget.passkeys,
                                                                                      child: ContactsScope(contacts: widget.contacts, child: child ?? const SizedBox.shrink()),
                                                                                    ),
                                                                                  ),
                                                                                ),
                                                                              ),
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    // Its own route, so a browser level coming does not build the
    // Agenda anew (BrowserHomeRoute). There are no named pages.
    onGenerateRoute: (_) => null,
    onGenerateInitialRoutes: (_) => [
      BrowserHomeRoute<void>(
        settings: const RouteSettings(name: Navigator.defaultRouteName),
        builder: (_) => _home(),
      ),
    ],
  );

  _Home _home() => _Home(
    store: widget.store,
    notes: _notes,
    places: _places,
    trail: _trail,
    alarms: _alarms,
    autoSync: _autoSync,
    mail: _mail,
    mirror: _mirror,
    lock: _lock,
    routes: _routes,
    requests: widget.requests,
    shortcuts: widget.shortcuts,
    bundles: widget.bundles,
    profile: _profile,
    speech: _speechModel,
    join: widget.join,
    hosting: widget.hosting,
    help: widget.help,
    onThemeChanged: _themeChanged,
    pager: _pager,
  );

  /// Shows the theme this Device chose in Settings at once, its "Fat
  /// fingers" (#224) and its text size (#326, obf-1019).
  void _themeChanged() => setState(() {
    shownDateStyle = widget.store.dateStyle;
    shownRegionDateStyle = phoneRegionDateStyle();
    shownFirstDay = widget.store.firstDay;
    _themeMode = themeModeOf(widget.store.themeChoice);
    _fatFingers = widget.store.fatFingers;
    _pictograms = widget.store.pictograms;
    _textSize = widget.store.textSize;
    _light = lookTheme(
      Brightness.light,
      fatFingers: _fatFingers,
      pictograms: _pictograms,
      textSize: _textSize,
      tapMarks: _tapInk,
    );
    _dark = lookTheme(
      Brightness.dark,
      fatFingers: _fatFingers,
      pictograms: _pictograms,
      textSize: _textSize,
      tapMarks: _tapInk,
    );
  });
}

/// Keeps track of the routes on the app's navigator, bottom first, so
/// the browser can go when the app locks while Capture stays.
class RouteStack extends NavigatorObserver {
  final _routes = <Route<dynamic>>[];

  /// The routes now, bottom first.
  List<Route<dynamic>> get routes => List.unmodifiable(_routes);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final at = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (newRoute == null) {
      if (at >= 0) _routes.removeAt(at);
    } else if (at < 0) {
      _routes.add(newRoute);
    } else {
      _routes[at] = newRoute;
    }
  }
}

/// This Device's first start: its first screen, then the Starter Set
/// for someone new, or a restore, or a Device of one's own added and
/// synced; then the speech model offer where there is a speech layer,
/// then the alarm setup where there are alarms, the Agenda after them. Keeps the alarms in
/// step while the app runs, shows the full-screen alarm on top while
/// one rings, the Nudge screen when the Nudge's notification was
/// tapped, the Unsorted list when the Agenda widget's Unsorted
/// count was and a pick's entry form when its pick was, a Tally's entry
/// page when its shortcut on the home screen was (#284), and imports the bundles other apps opened with this one
/// and opens the Profile card links tapped in them.
/// While the App Lock is locked, the lock screen stands in
/// front of the Agenda, which still opens Capture for shares and quick
/// entry points; what was open of the browser goes when the app locks
/// again, while Capture and the full-screen alarm stay, and the Nudge
/// screen, the Unsorted list, a pick's entry form and a Tally's entry
/// page wait for the unlock.
class _Home extends StatefulWidget {
  final Store store;
  final Notes notes;
  final Places places;
  final BrowserTrail trail;
  final AlarmSync alarms;
  final AutoSync autoSync;
  final MailFetcher mail;
  final CalendarMirror mirror;
  final AppLock lock;
  final RouteStack routes;
  final CaptureRequests requests;
  final HomeShortcuts shortcuts;
  final BundlePlatform bundles;
  final OwnProfileModel profile;
  final SpeechModel speech;
  final Join join;
  final StartHosting hosting;
  final HelpSetup? help;
  final VoidCallback onThemeChanged;
  final HomePager pager;

  const _Home({
    required this.store,
    required this.notes,
    required this.places,
    required this.trail,
    required this.alarms,
    required this.autoSync,
    required this.mail,
    required this.mirror,
    required this.lock,
    required this.routes,
    required this.requests,
    required this.shortcuts,
    required this.bundles,
    required this.profile,
    required this.speech,
    required this.join,
    required this.hosting,
    required this.help,
    required this.onThemeChanged,
    required this.pager,
  });

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  /// Not offered once Areas arrived from another Device, which planted
  /// its own (ADR 0008: the flag is this Device's).
  late bool _starterSetOffered = !widget.places.starterSetDue;

  /// Whether "New to Old Brain Fix" was picked on the first screen: the
  /// Starter Set shows, and Back goes to the first screen again.
  var _new = false;

  /// Whether a Backup may be restored: only into an empty log, and only
  /// where a file can be picked; worked out once.
  late final bool _restorable =
      widget.bundles.available && widget.store.currentSeq() == 0;

  /// The Backup Android's Auto Backup brought back with the app, found
  /// on the first start (ADR 0010): opened at once, asking for the
  /// passphrase or the recovery key.
  String? _found;

  /// Whether the speech model is offered now: right after the Starter
  /// Set, a restore or a Device added on the first start, and never again, as Settings
  /// offers it as well.
  var _speechOfferDue = false;

  /// The speech model a restored Backup names (obf-1098), offered in its
  /// place while it is not in use here.
  SpeechModelChoice? _restoredModel;

  /// Whether a restored Backup's speech model, not taken up on an
  /// earlier start, is still to be announced once the check is done.
  var _restoredModelDue = false;
  late bool _alarmSetupDone =
      widget.store.alarmSetupDone || !widget.alarms.platform.available;
  late final AppLifecycleListener _lifecycle;

  /// The full-screen alarm on screen, and what it shows.
  Route<void>? _ringRoute;
  Ringing? _ringShown;

  /// Whether the app is locked, as shown.
  late bool _locked = widget.lock.locked;

  /// The Agenda and the Areas list beside it (#258), the app's.
  HomePager get _pager => widget.pager;

  /// The Nudge screen and the Unsorted list, asked for while locked, and
  /// Conflicts a sync brought meanwhile.
  var _nudgeWaiting = false;
  var _changesWaiting = false;
  var _unsortedWaiting = false;
  WidgetPick? _pickWaiting;

  /// The Area, Topic or Note whose place widget was tapped while locked
  /// (obf-1329).
  AppLink? _placeWaiting;
  ({OpenedOccurrence opened, TapArrival? arrival})? _occurrenceWaiting;

  /// The way an Occurrence's notification tap reaches the Agenda
  /// (obf-1039).
  final _agendaFocus = AgendaFocus();

  /// The Note of the Tally whose shortcut was tapped while locked (#284).
  String? _tallyWaiting;

  /// Whether the user came from a Tally's shortcut and has not left the
  /// app since: only then does closing its entry page go back.
  var _fromShortcut = false;
  late final StreamSubscription<void> _tallyAsked;

  /// Whether the bundles of the Changes Nudge are going out now.
  var _sendingChanges = false;
  var _conflictsWaiting = false;

  late final StreamSubscription<void> _bundlesOpened;

  /// Sent Items and Profile card files other apps opened with this one
  /// while it was locked, and card files opened before the first start
  /// made the own Profile.
  final _openedWaiting = <String>[];

  @override
  void initState() {
    super.initState();
    _restoredModelDue =
        _starterSetOffered && widget.store.speechModelOffer != null;
    _bundlesOpened = widget.bundles.opened.listen(
      (_) => unawaited(_importOpened()),
    );
    _tallyAsked = widget.shortcuts.arrived.listen(
      (_) => unawaited(_tallyOpened()),
    );
    widget.profile.addListener(_profileMade);
    widget.alarms.addListener(_ringChanged);
    widget.alarms.addListener(_nudgeOpened);
    widget.alarms.addListener(_changesOpened);
    widget.alarms.addListener(_catchUpOpened);
    widget.alarms.addListener(_unsortedOpened);
    widget.alarms.addListener(_pickOpened);
    widget.alarms.addListener(_placeOpened);
    widget.alarms.addListener(_occurrenceOpened);
    widget.alarms.addListener(_ringTapped);
    widget.lock.addListener(_lockChanged);
    widget.speech.addListener(_speechChanged);
    widget.autoSync.addListener(_conflictsSynced);
    widget.autoSync.addListener(_updatesNeeded);
    widget.autoSync.syncing.addListener(_syncing);
    // Paired Devices sync while the app shows, from the first frame on:
    // what it brings is announced.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.autoSync.shown();
      // The Mails forwarded meanwhile (obf-1323), quietly without a
      // Mailbox.
      unawaited(widget.mail.fetch());
      // A bundle, Sent Item or Profile card file that opened the app.
      unawaited(_importOpened());
      // A Tally's shortcut that opened the app (#284).
      unawaited(_tallyOpened());
      unawaited(_autoBackupStart());
      unawaited(_offerSavedLogin());
      // Past the first start already: what this version's help Notes
      // still owe (#180), an update's What's new.
      if (_starterSetOffered) _helpDue(fresh: false);
      _speechChanged();
    });
    // Back from the background, or from a settings page: apply what was
    // tapped meanwhile, see what is allowed now, arm again. Arms on the
    // way out as well, so a changed Device setting is armed even when the
    // log did not change.
    _lifecycle = AppLifecycleListener(
      onResume: _resumed,
      onHide: _hidden,
      onShow: widget.lock.shown,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    widget.alarms.setTexts(
      context.t,
      Localizations.localeOf(context).toString(),
    );
    widget.mirror.setTexts(context.t);
    SpeechScope.of(context)?.transcriber.setTexts(context.t);
  }

  /// Whether "Syncing" was said since the app came into view.
  var _syncingSaid = false;

  /// A sync of this Device started: a screen reader hears so once each
  /// time the app comes into view, not with every sync while it shows;
  /// the bar's activity icon shows every one (#225, obf-1326).
  void _syncing() {
    // A sync may bring the person's date style (obf-1328) and first day
    // of the week (obf-1376) from another of their Devices: the screens
    // built from then on show them.
    if (!widget.autoSync.syncing.value) {
      shownDateStyle = widget.store.dateStyle;
      shownRegionDateStyle = phoneRegionDateStyle();
      shownFirstDay = widget.store.firstDay;
    }
    if (!mounted || _syncingSaid || !widget.autoSync.syncing.value) return;
    if (!MediaQuery.accessibleNavigationOf(context)) return;
    _syncingSaid = true;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        context.t.syncSyncing,
        Directionality.of(context),
      ),
    );
  }

  void _hidden() {
    // A sync out of sight is not announced; one after coming back is.
    _syncingSaid = true;
    // Back later from anywhere else, the app stays when the page closes.
    _fromShortcut = false;
    widget.lock.hidden();
    unawaited(widget.alarms.refresh());
    widget.autoSync.hidden();
  }

  /// Back from the background: the alarms as above, the calendar mirror
  /// in step with what other Devices synced meanwhile, a sync with the
  /// paired Devices, and a fetch of the Mailbox (obf-1323).
  void _resumed() {
    _syncingSaid = false;
    unawaited(widget.alarms.refresh());
    unawaited(widget.mirror.sync());
    widget.autoSync.shown();
    unawaited(widget.mail.fetch());
    unawaited(_offerSavedLogin());
  }

  /// A Login a save from another app made as the first (obf-1263): the
  /// Area for passwords is offered for it, once, past the App Lock.
  Future<void> _offerSavedLogin() async {
    if (!mounted || runOver(widget.store) || widget.lock.locked) return;
    final noteId = Autofill.takeFirstLogin(widget.store);
    if (noteId == null) return;
    await offerPasswordsArea(context, widget.store, noteId);
  }

  /// An automatic sync, now or in the background, or the shared folder
  /// needs an update of the app here or on another Device, or a setting
  /// a newer version saved was kept (ADR 0034): announced at the top,
  /// once (ADR 0019), which Device behind the tap.
  void _updatesNeeded() {
    if (!mounted) return;
    final t = context.t;
    for (final (source, where) in widget.autoSync.takeUpdates()) {
      final settings = source == UpdateNotices.settingsSource;
      announceFailure(
        context,
        settings ? t.settingsUpdateNeeded : t.updateNeeded,
        title: t.updateNeededTitle,
        cause: updateNoticeText(t, widget.store, source, where),
        fix: settings ? t.settingsUpdateFix : t.updateFix,
        details: 'update needed: ${where.name}',
      );
    }
  }

  /// An automatic sync, now or in the background, brought Conflicts:
  /// announced at the top, a tap away from the list.
  void _conflictsSynced() {
    if (!mounted || widget.autoSync.takeConflicts() == 0) return;
    // Not past the App Lock: announced once it is unlocked.
    if (widget.lock.locked) {
      _conflictsWaiting = true;
      return;
    }
    _announceConflicts();
  }

  void _announceConflicts() {
    _conflictsWaiting = false;
    final store = widget.store;
    final count = visibleConflicts(
      store,
      widget.lock,
      store.conflicts(),
    ).length;
    if (count == 0) return;
    final navigator = Navigator.of(context);
    AnnouncementsScope.of(context)?.announce(
      context.t.hostConflicts(count),
      onTap: () => unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => ConflictsScreen(store: store),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    widget.alarms.removeListener(_ringChanged);
    widget.alarms.removeListener(_nudgeOpened);
    widget.alarms.removeListener(_changesOpened);
    widget.alarms.removeListener(_catchUpOpened);
    widget.alarms.removeListener(_unsortedOpened);
    widget.alarms.removeListener(_pickOpened);
    widget.alarms.removeListener(_placeOpened);
    widget.alarms.removeListener(_occurrenceOpened);
    widget.alarms.removeListener(_ringTapped);
    widget.lock.removeListener(_lockChanged);
    widget.speech.removeListener(_speechChanged);
    widget.autoSync.removeListener(_conflictsSynced);
    widget.autoSync.removeListener(_updatesNeeded);
    widget.autoSync.syncing.removeListener(_syncing);
    unawaited(_bundlesOpened.cancel());
    unawaited(_tallyAsked.cancel());
    widget.profile.removeListener(_profileMade);
    _lifecycle.dispose();
    _agendaFocus.dispose();
    super.dispose();
  }

  /// Imports the bundles other apps opened with this one, announcing
  /// what each brought; Conflicts as an automatic sync's, not past the
  /// App Lock. A Sent Item among them opens its preview, behind the App
  /// Lock once it is unlocked. A Profile card file (#144) opens the
  /// person's Profile, and a Pack (#164) its tree, which is browsing, so
  /// each waits for the unlock as
  /// well; nor before the first start made the own Profile, so nothing is
  /// kept before the user chose to restore or add a Device of theirs.
  Future<void> _importOpened() async {
    _openedWaiting.addAll(await widget.bundles.takeOpened());
    final paths = [..._openedWaiting];
    _openedWaiting.clear();
    var conflicts = 0;
    for (final path in paths) {
      if (!mounted) return;
      // A Pack names its sender as a card does (#164); an AXT file
      // shows its records as a Pack does (obf-1146).
      final card =
          isProfileCardFile(path) || await isPackFile(path) || isAxtFile(path);
      if (!mounted) return;
      // A Sent Item, a card or a Pack shows what is in it: not past the
      // App Lock.
      if ((widget.lock.locked && (card || isSentItemFile(path))) ||
          (card && widget.profile.profile == null)) {
        _openedWaiting.add(path);
        continue;
      }
      conflicts += await openReceivedFile(context, widget.store, path);
    }
    if (!mounted || conflicts == 0) return;
    if (widget.lock.locked) {
      _conflictsWaiting = true;
      return;
    }
    _announceConflicts();
  }

  /// The first start made the own Profile: the card files that waited
  /// for it open.
  void _profileMade() {
    if (_openedWaiting.isEmpty || widget.profile.profile == null) return;
    unawaited(_importOpened());
  }

  /// Opens the full-screen alarm when one starts ringing, and closes it
  /// once it is answered or stops.
  void _ringChanged() {
    if (!mounted) return;
    final ringing = widget.alarms.ringing;
    if (ringing == _ringShown) return;
    final navigator = Navigator.of(context);
    final open = _ringRoute;
    if (open != null && open.isActive) navigator.removeRoute(open);
    _ringRoute = null;
    _ringShown = ringing;
    if (ringing == null) return;
    final route = MaterialPageRoute<void>(
      settings: const RouteSettings(name: LockFreeRoutes.ring),
      fullscreenDialog: true,
      builder: (_) => RingScreen(alarms: widget.alarms, ring: ringing),
    );
    _ringRoute = route;
    unawaited(navigator.push(route));
  }

  /// Notes a tap on the full-screen alarm's notification in the trace
  /// of the taps (obf-1039): it shows the full-screen alarm while one
  /// rings, else the app as it was.
  void _ringTapped() {
    if (!mounted) return;
    final arrival = widget.alarms.takeTapArrived(const {'ring'});
    if (arrival == null) return;
    notificationTaps.record(
      kind: 'ring',
      arrival: arrival,
      went: widget.alarms.ringing == null ? TapWent.agenda : TapWent.ring,
    );
  }

  /// Shows the lock screen when the app locks, with the browser gone,
  /// and what waited for the unlock after it.
  void _lockChanged() {
    if (!mounted) return;
    final locked = widget.lock.locked;
    if (locked == _locked) return;
    setState(() => _locked = locked);
    if (locked) {
      _clearBrowsing();
      return;
    }
    if (_nudgeWaiting) _openNudge();
    if (_changesWaiting) unawaited(_sendWaitingChanges());
    if (_conflictsWaiting) _announceConflicts();
    if (_openedWaiting.isNotEmpty) unawaited(_importOpened());
    if (_unsortedWaiting) {
      _unsortedWaiting = false;
      unawaited(openUnsorted(context, widget.notes, widget.places));
    }
    if (_pickWaiting case final pick?) {
      _pickWaiting = null;
      unawaited(_openPick(pick));
    }
    if (_placeWaiting case final place?) {
      _placeWaiting = null;
      unawaited(followAppLink(context, place));
    }
    if (_occurrenceWaiting case (:final opened, :final arrival)?) {
      _occurrenceWaiting = null;
      _showOccurrence(opened, arrival);
    }
    if (_tallyWaiting case final noteId?) {
      _tallyWaiting = null;
      unawaited(_openTally(noteId));
    }
    unawaited(_offerSavedLogin());
  }

  /// Removes every route over the first pages up to the first that needs
  /// no unlocking: Capture, and what it opened, stays and the full-screen
  /// alarm too, the browser goes, and the Dashboard, the start page,
  /// shows again (obf-1276). Unsaved text in the editor is kept in its
  /// draft.
  void _clearBrowsing() {
    _pager.jumpToStart();
    final navigator = Navigator.of(context);
    final routes = widget.routes.routes;
    final free = routes.indexWhere(LockFreeRoutes.contains);
    final end = free < 0 ? routes.length : free;
    if (end <= 1) return;
    for (final route in routes.sublist(1, end).reversed) {
      navigator.removeRoute(route);
    }
  }

  /// Capture from the lock screen, the same as "+" on the Agenda.
  void _capture(CaptureWay way) => unawaited(
    captureNote(
      context,
      widget.notes,
      voice: way == CaptureWay.voice,
      photo: way == CaptureWay.photo,
      gallery: way == CaptureWay.gallery,
      paste: way == CaptureWay.paste,
      file: way == CaptureWay.file,
      onChanged: () {},
    ),
  );

  /// Opens the Nudge screen when the Nudge's notification was tapped.
  void _nudgeOpened() {
    if (!mounted || !widget.alarms.takeNudgeOpened()) return;
    final locked = widget.lock.locked;
    notificationTaps.record(
      kind: 'nudge',
      arrival: widget.alarms.takeTapArrived(const {'nudge'}),
      went: locked ? TapWent.locked : TapWent.nudge,
    );
    if (locked) {
      _nudgeWaiting = true;
      return;
    }
    _openNudge();
  }

  void _openNudge() {
    _nudgeWaiting = false;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              NudgeScreen(notes: widget.notes, places: widget.places),
        ),
      ),
    );
  }

  /// Shows the Agenda with its Missed Summary when the Catch-up
  /// Notification was tapped (obf-1039), from whatever page the app
  /// showed, as an app link to the Agenda does. Behind the App Lock the
  /// lock has put the Agenda under it already.
  void _catchUpOpened() {
    if (!mounted || !widget.alarms.takeCatchUpOpened()) return;
    notificationTaps.record(
      kind: 'catchUp',
      arrival: widget.alarms.takeTapArrived(const {'catchUp'}),
      went: TapWent.agenda,
    );
    if (widget.lock.locked) return;
    _backToAgenda();
  }

  /// Back to the Agenda from whatever page shows, the Areas list too:
  /// each page closes as Back closes it, up to Capture, the full-screen
  /// alarm or a page that holds its leaving to save or ask first (#275),
  /// which stay over it, nothing typed lost (obf-1039).
  void _backToAgenda() {
    Navigator.of(context).popUntil(
      (route) =>
          route.isFirst ||
          LockFreeRoutes.contains(route) ||
          route.popDisposition == RoutePopDisposition.doNotPop,
    );
    _pager.jumpToAgenda();
  }

  /// Sends the waiting changes when the Changes Nudge's notification was
  /// tapped (#109); behind the App Lock they wait for the unlock.
  void _changesOpened() {
    if (!mounted || !widget.alarms.takeChangesOpened()) return;
    notificationTaps.record(
      kind: 'changes',
      arrival: widget.alarms.takeTapArrived(const {'changes'}),
      went: widget.lock.locked ? TapWent.locked : TapWent.changes,
    );
    if (widget.lock.locked) {
      _changesWaiting = true;
      return;
    }
    unawaited(_sendWaitingChanges());
  }

  /// Offers each person the Changes Nudge covers their bundle, one share
  /// sheet after another; a sheet left without an app passes to the next
  /// person and keeps the Changes Nudge for that one.
  Future<void> _sendWaitingChanges() async {
    _changesWaiting = false;
    if (_sendingChanges) return;
    _sendingChanges = true;
    try {
      for (final person in widget.alarms.changesWaiting) {
        if (!mounted) return;
        await sendChanges(
          store: widget.store,
          bundles: widget.bundles,
          t: context.t,
          announcements: AnnouncementsScope.of(context),
          navigator: Navigator.of(context, rootNavigator: true),
          person: person,
          onSent: widget.alarms.replan,
        );
      }
    } finally {
      _sendingChanges = false;
    }
  }

  /// Opens the Unsorted list when the Agenda widget's Unsorted count
  /// was tapped.
  void _unsortedOpened() {
    if (!mounted || !widget.alarms.takeUnsortedOpened()) return;
    if (widget.lock.locked) {
      _unsortedWaiting = true;
      return;
    }
    unawaited(openUnsorted(context, widget.notes, widget.places));
  }

  /// Opens a pick's entry form when it was tapped on the Agenda widget
  /// (#209); behind the App Lock it waits for the unlock.
  void _pickOpened() {
    if (!mounted) return;
    final pick = widget.alarms.takePickOpened();
    if (pick == null) return;
    if (widget.lock.locked) {
      _pickWaiting = pick;
      return;
    }
    unawaited(_openPick(pick));
  }

  /// Opens the Area, Topic or Note whose place widget was tapped
  /// (obf-1329) as its app link does: one in a closed locked Area after
  /// the fingerprint or PIN, one gone says "Not available here"; behind
  /// the App Lock it waits for the unlock.
  void _placeOpened() {
    if (!mounted) return;
    final place = widget.alarms.takePlaceOpened();
    if (place == null) return;
    if (widget.lock.locked) {
      _placeWaiting = place;
      return;
    }
    unawaited(followAppLink(context, place));
  }

  /// Opens the entry form of today's [pick], as its box on the Agenda
  /// does: its locked Area first. A pick no longer there, or one this
  /// Device may not record for, opens nothing, the Agenda being open.
  Future<void> _openPick(WidgetPick pick) async {
    final store = widget.store;
    final today = Sessions(store)
        .today(deviceWallClock)
        .where(
          (o) =>
              o.session.id == pick.sessionId &&
              o.occurrence.key == pick.occurrenceKey,
        )
        .firstOrNull;
    final picked = today?.picks
        .where((p) => p.noteId == pick.noteId)
        .firstOrNull;
    if (today == null || picked == null) return;
    if (!opensPick(store, pick.sessionId, picked)) return;
    final lock = LockScope.of(context);
    final areaId = switch (picked.note) {
      final note? => AreaLocks(store).lockedAreaOf(note),
      null => null,
    };
    if (areaId != null) {
      final area = widget.places.areaById(areaId);
      final open = await openLockedArea(
        context,
        lock,
        areaId,
        area == null ? '' : areaName(context.t, area),
      );
      if (!open || !mounted) return;
    }
    await openPick(context, widget.notes, today, picked);
    lock?.closeAreas();
  }

  /// Shows the Occurrence whose notification was tapped on the Agenda,
  /// marked (obf-1039); behind the App Lock it waits for the unlock.
  void _occurrenceOpened() {
    if (!mounted) return;
    final opened = widget.alarms.takeOccurrenceOpened();
    if (opened == null) return;
    final arrival = widget.alarms.takeTapArrived(occurrenceTapKinds);
    if (widget.lock.locked) {
      _occurrenceWaiting = (opened: opened, arrival: arrival);
      notificationTaps.record(
        kind: 'occurrence',
        arrival: arrival,
        ids: _tapIds(opened),
        went: TapWent.locked,
      );
      return;
    }
    _showOccurrence(opened, arrival);
  }

  /// The ids of [opened] as the trace of the taps notes them: never a
  /// Note's text.
  static Map<String, String> _tapIds(OpenedOccurrence opened) => {
    'routine': opened.routineId,
    'occurrence': opened.occurrenceKey,
  };

  /// Shows the Agenda, from whatever page the app showed, as the
  /// Catch-up Notification does ([_backToAgenda]), with [opened] marked
  /// where it lists it. A Routine or Note gone or in the trash shows the
  /// Agenda alone. The trace of the taps notes where it went.
  void _showOccurrence(OpenedOccurrence opened, TapArrival? arrival) {
    void traced(String went) => notificationTaps.record(
      kind: 'occurrence',
      arrival: arrival,
      ids: _tapIds(opened),
      went: went,
    );
    _backToAgenda();
    final routine = Routines(widget.store).byId(opened.routineId);
    final note = routine == null ? null : widget.notes.byId(routine.noteId);
    if (routine == null ||
        routine.isTrashed ||
        note == null ||
        note.isTrashed) {
      traced(TapWent.agendaGone);
      return;
    }
    _agendaFocus.show(
      opened,
      (found) => traced(switch (found) {
        AgendaFound.today => TapWent.agendaToday,
        AgendaFound.missed => TapWent.agendaMissed,
        AgendaFound.comingDay => TapWent.agendaLater,
        AgendaFound.done => TapWent.agendaDone,
        AgendaFound.skipped => TapWent.agendaSkipped,
        AgendaFound.nowhere => TapWent.agendaNowhere,
      }),
    );
  }

  /// Opens the entry page of the Tally whose shortcut on the home screen
  /// was tapped (#284); behind the App Lock it waits for the unlock, as a
  /// pick's entry form does.
  Future<void> _tallyOpened() async {
    final noteId = await widget.shortcuts.take();
    if (noteId == null || !mounted) return;
    _fromShortcut = true;
    if (widget.lock.locked) {
      _tallyWaiting = noteId;
      return;
    }
    await _openTally(noteId);
  }

  /// Opens the entry page of the Tally of [noteId], its locked Area
  /// first, and once it closes, saved or not, goes back to where the
  /// user was, as long as they came from the shortcut and did not leave
  /// the app meanwhile. A Tally deleted, in the trash or no longer this
  /// Device's to add to opens only the app, and says so at the top.
  Future<void> _openTally(String noteId) async {
    final store = widget.store;
    final note = widget.notes.byId(noteId);
    if (note == null ||
        note.isTrashed ||
        !Tallies(store).isTally(noteId) ||
        !store.mayWriteIn(noteId)) {
      AnnouncementsScope.of(context)?.announce(context.t.tallyShortcutGone);
      return;
    }
    final lock = LockScope.of(context);
    final areaId = AreaLocks(store).lockedAreaOf(note);
    if (areaId != null) {
      final area = widget.places.areaById(areaId);
      final open = await openLockedArea(
        context,
        lock,
        areaId,
        area == null ? '' : areaName(context.t, area),
      );
      if (!open || !mounted) return;
    }
    await addTallyEntry(context, widget.notes, noteId);
    lock?.closeAreas();
    if (!mounted || !_fromShortcut) return;
    _fromShortcut = false;
    await widget.shortcuts.leave();
  }

  /// Plants what the user kept of the Starter Set and keeps Simple or
  /// Advanced (#197) for all of their own Devices; it is not offered
  /// again on this Device.
  void _plant(Set<String> picked, bool advanced) {
    widget.store.advanced = advanced;
    widget.places.plantStarterSet(picked);
    widget.store.starterSetOffered = true;
    unawaited(widget.profile.applyDefaults());
    _helpDue(fresh: true);
    setState(() {
      _starterSetOffered = true;
      _speechOfferDue = _speechWanted;
    });
  }

  /// Whether the speech model is worth offering: there is a speech layer,
  /// Whisper may run here, and no model is in place, or not the one a
  /// restored Backup names.
  bool get _speechWanted {
    final speech = widget.speech;
    if (!speech.platform.available) return false;
    return switch (speech.status) {
      ModelStatus.unsupported => false,
      ModelStatus.ready =>
        _restoredModel != null && speech.current?.name != _restoredModel?.name,
      _ => true,
    };
  }

  /// The offer goes once the check finds a model in place or that Whisper
  /// does not run here; a restored Backup's model goes with it, dropped
  /// once in use ([SpeechModel]). One not taken up on an earlier start is
  /// announced at the top once the check is done, once.
  void _speechChanged() {
    if (!mounted) return;
    final speech = widget.speech;
    if (speech.status == ModelStatus.checking) return;
    if (_restoredModelDue) {
      _restoredModelDue = false;
      _announceRestoredModel();
    }
    if (!_speechOfferDue || _speechWanted) return;
    if (!speech.platform.available ||
        speech.status == ModelStatus.unsupported) {
      widget.store.dropSpeechModelOffer();
    }
    setState(() {
      _speechOfferDue = false;
      _restoredModel = null;
    });
  }

  /// A restored Backup's speech model still offered on a later start:
  /// at the top, once, a tap downloading it or picking its file again.
  /// Settings offers it after that.
  void _announceRestoredModel() {
    final store = widget.store;
    final offer = store.speechModelOffer;
    if (offer == null) return;
    store.dropSpeechModelOffer();
    final speech = widget.speech;
    if (!speech.platform.available ||
        speech.status == ModelStatus.unsupported ||
        speech.current?.name == offer.name) {
      return;
    }
    final model = WhisperModel.values.asNameMap()[offer.name];
    if (model == null) return;
    final t = context.t;
    final fromFile = offer.source == SpeechModelSource.file;
    AnnouncementsScope.of(context)?.announce(
      fromFile ? t.speechRestoredPick : t.speechRestoredDownload,
      onTap: () {
        if (!mounted) return;
        unawaited(
          fetchSpeechModel(
            context,
            fromFile ? speech.pick : () => speech.download(model),
          ),
        );
      },
    );
  }

  /// Starts the speech model's download in the background, the one a
  /// restored Backup names or else the base one, announced at the top
  /// should it fail, and goes on with the setup at once.
  void _downloadSpeech() {
    final model =
        WhisperModel.values.asNameMap()[_restoredModel?.name] ??
        WhisperModel.base;
    unawaited(fetchSpeechModel(context, () => widget.speech.download(model)));
    setState(() => _speechOfferDue = false);
  }

  /// Takes a restored Backup's model from the file the user picks again,
  /// as [_downloadSpeech] does.
  void _pickSpeech() {
    unawaited(fetchSpeechModel(context, widget.speech.pick));
    setState(() => _speechOfferDue = false);
  }

  /// Not now: a restored Backup's model is not offered again here;
  /// Settings offers every model.
  void _skipSpeech() {
    if (_restoredModel != null) widget.store.dropSpeechModelOffer();
    setState(() {
      _speechOfferDue = false;
      _restoredModel = null;
    });
  }

  /// The platform's backup is told the opt-in this Device keeps, and on
  /// the first start a Backup that came back with the app is offered at
  /// once.
  Future<void> _autoBackupStart() async {
    final folders = widget.autoSync.folders;
    await folders.setAutoBackup(widget.store.autoBackupOn);
    if (_starterSetOffered || widget.store.currentSeq() != 0) return;
    final dir = await folders.autoBackupDir();
    if (!mounted || dir == null) return;
    final found = newestBackupIn(dir);
    if (found == null) return;
    setState(() => _found = found);
    await _restore();
  }

  /// Restores a Backup into the empty log; the Starter Set is not
  /// offered after, the Areas came with it. The one that came back with
  /// the app is removed once restored.
  Future<void> _restore() async {
    final found = _found;
    final restored = await Navigator.of(context).push<RestoreResult>(
      MaterialPageRoute(
        builder: (_) => RestoreScreen(
          store: widget.store,
          found: found != null && File(found).existsSync() ? found : null,
          folders: widget.autoSync.folders,
        ),
      ),
    );
    if (!mounted || restored == null) return;
    if (found != null) {
      try {
        File(found).deleteSync();
      } on FileSystemException {
        // Gone already.
      }
      _found = null;
    }
    widget.store.starterSetOffered = true;
    // The playback speed came with it, and the Device's other settings
    // (obf-1098): the look and the tips show them at once.
    final store = widget.store;
    VoiceScope.playbackOf(context)?.speed.value = store.playbackSpeed;
    widget.onThemeChanged();
    TipsSwitch.of(store).value = store.localSetting(tipsOffKey) != 'true';
    _setUpAfterwards();
  }

  /// Adds this Device to the user's others: paired either way round and
  /// synced, it holds their Profile, Areas and the rest, and goes on with
  /// this Device's own setup, without the Starter Set. Back, a failure or
  /// a Device turned away leave the first screen as it was.
  Future<void> _addDevice() async {
    final synced = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SyncScreen(
          store: widget.store,
          join: widget.join,
          host: widget.hosting,
          firstStart: true,
        ),
      ),
    );
    if (!mounted || synced != true) return;
    widget.store.starterSetOffered = true;
    _setUpAfterwards();
  }

  /// After a restore or a Device added: what came with it is in place;
  /// the Profile is there already, the defaults only fill a gap.
  void _setUpAfterwards() {
    final offer = widget.store.speechModelOffer;
    setState(() {
      _starterSetOffered = true;
      _restoredModel = offer;
      _speechOfferDue = _speechWanted;
      if (!_speechOfferDue) _restoredModel = null;
    });
    // The model a restored Backup names, in use already or not to be run
    // here, is not offered.
    if (offer != null && !_speechOfferDue) {
      widget.store.dropSpeechModelOffer();
    }
    unawaited(widget.profile.applyDefaults());
    _helpDue(fresh: true);
    // Restored or synced in, texts earlier versions kept beside files go
    // into their Notes now, as at a start (obf-1234).
    Notes(widget.store).moveExtractedTexts(deviceWallClock);
    unawaited(widget.alarms.refresh());
    widget.autoSync.devicesChanged();
  }

  /// Makes the help Notes due (#180) once the own Profile exists, which
  /// their ids are made from; [fresh] right after the first start, which
  /// makes no What's new. Nothing without [_Home.help].
  void _helpDue({required bool fresh}) {
    final help = widget.help;
    if (help == null) return;
    final t = context.t;
    unawaited(() async {
      await widget.profile.applyDefaults();
      if (!mounted) return;
      await makeHelpNotes(
        widget.store,
        help.source,
        t,
        version: help.version,
        fresh: fresh,
      );
    }());
  }

  /// The alarm setup was walked through; it is not offered again here.
  void _setUp() {
    widget.store.alarmSetupDone = true;
    setState(() => _alarmSetupDone = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_starterSetOffered && _new) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _new = false);
        },
        child: StarterSetScreen(onDone: _plant),
      );
    }
    if (!_starterSetOffered) {
      return FirstStartScreen(
        onNew: () => setState(() => _new = true),
        onAddDevice: () => unawaited(_addDevice()),
        onRestore: _restorable || _found != null
            ? () => unawaited(_restore())
            : null,
      );
    }
    if (_speechOfferDue) {
      return SpeechOfferScreen(
        model: widget.speech,
        restored: _restoredModel,
        onDownload: _downloadSpeech,
        onPick: _pickSpeech,
        onSkip: _skipSpeech,
      );
    }
    if (!_alarmSetupDone) {
      return SetupScreen(alarms: widget.alarms, onDone: _setUp);
    }
    // The Agenda stays behind the lock screen, hidden, so shares and
    // quick entry points still open Capture.
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: _locked,
          child: TickerMode(
            enabled: !_locked,
            child: HomePages(
              pager: _pager,
              dashboard: DashboardScreen(
                notes: widget.notes,
                places: widget.places,
                trail: widget.trail,
                alarms: widget.alarms,
                profile: widget.profile,
                onThemeChanged: widget.onThemeChanged,
                pager: _pager,
              ),
              agenda: AgendaScreen(
                notes: widget.notes,
                places: widget.places,
                trail: widget.trail,
                alarms: widget.alarms,
                requests: widget.requests,
                pager: _pager,
                focus: _agendaFocus,
              ),
              areas: AreasScreen(
                notes: widget.notes,
                places: widget.places,
                trail: widget.trail,
                onBack: _pager.showAgenda,
                pageShown: _pager.shown,
              ),
            ),
          ),
        ),
        if (_locked) LockScreen(lock: widget.lock, onCapture: _capture),
      ],
    );
  }
}
