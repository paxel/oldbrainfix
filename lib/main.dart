import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'l10n/app_localizations.dart';
import 'src/about_screen.dart';
import 'src/agenda_reader.dart';
import 'src/alarm_platform.dart';
import 'src/alarm_sync.dart';
import 'src/announcements.dart';
import 'src/app.dart';
import 'src/appointments.dart';
import 'src/auto_sync.dart';
import 'src/autofill_platform.dart';
import 'src/passkey_platform.dart';
import 'src/bundle_platform.dart';
import 'src/calendar_mirror.dart';
import 'src/calendar_platform.dart';
import 'src/contacts_platform.dart';
import 'src/capture_requests.dart';
import 'src/context_platform.dart';
import 'src/crash_guard.dart';
import 'src/drafts.dart';
import 'src/file_platform.dart';
import 'src/folder_platform.dart';
import 'src/help_notes.dart';
import 'src/home_shortcuts.dart';
import 'src/host_screen.dart';
import 'src/import_run.dart';
import 'src/linked_from_reader.dart';
import 'src/location.dart';
import 'src/mail_fetch.dart';
import 'src/lock_platform.dart';
import 'src/notification_taps.dart';
import 'src/ocr_platform.dart';
import 'src/pairing_platform.dart';
import 'src/photo_platform.dart';
import 'src/print_platform.dart';
import 'src/profile_platform.dart';
import 'src/routine_editor_screen.dart';
import 'src/secrets_platform.dart';
import 'src/speech_platform.dart';
import 'src/store_needs_update_screen.dart';
import 'src/sync_platform.dart';
import 'src/sync_runner.dart';
import 'src/voice_platform.dart';

/// The store the running app writes to; closed before Restart opens it
/// again.
Store? _store;

/// Stops what the running app does on its own before Restart closes its
/// store (obf-1059).
final _runStop = RunStop();

/// What the app has to say; one for the whole run, across Restarts.
final _announcements = Announcements();

/// The app's root navigator, where the report of a run that died opens.
final _navigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    registerLicenses();
    final dir = await getApplicationSupportDirectory();
    // Armed before the store opens: a failure while opening it has to
    // reach the user instead of dying in a zone with nothing to catch it.
    // Restart closes what is left and opens it again.
    await initCrashGuard(
      dir,
      restart: () {
        // The app that crashed first: its timers would read the closed
        // store, as its screens may never be taken down.
        try {
          _runStop.stop();
        } catch (_) {}
        try {
          _store?.close();
        } catch (_) {}
        unawaited(_openAndRun(dir));
      },
    );
    // Read the marker before arming it again: dirty means the last run
    // was killed without going out of sight first.
    if (await previousRunDied()) {
      final locale = basicLocaleListResolution(
        PlatformDispatcher.instance.locales,
        AppLocalizations.supportedLocales,
      );
      offerCrashReport(
        _announcements,
        lookupAppLocalizations(locale),
        navigator: _navigator,
      );
    }
    // The trace of the notification taps, beside the crash report
    // (obf-1039).
    notificationTaps.keepIn(dir);
    markRunning();
    watchRunning();
    await _openAndRun(dir);
  }, reportCrash);
}

/// Opens the store and starts the app. Separate from [main] because the
/// crash screen's Restart runs it again. A database a newer version saved
/// is not opened: one screen says so, with nothing else to do.
Future<void> _openAndRun(Directory dir) async {
  final work = await getTemporaryDirectory();
  // Legacy copies beside the database (ADR 0066), in no Backup.
  final legacy = legacyDirsOf(dir);
  final Store store;
  final path = '${dir.path}/oldbrainfix.db';
  try {
    store = Store.open(path);
  } on StoreNeedsUpdate {
    runApp(const StoreNeedsUpdateApp());
    return;
  }
  _store = store;
  // The version the help Notes are made for (#180); without it the app
  // starts without them.
  String? version;
  try {
    version = (await PackageInfo.fromPlatform()).version;
  } on Exception {
    version = null;
  }
  runApp(
    OldBrainFixApp(
      store: store,
      runStop: _runStop,
      announcements: _announcements,
      navigatorKey: _navigator,
      drafts: FileDrafts(Directory('${dir.path}/drafts')),
      location: const AndroidLocation(),
      // The one place the platform picks the alarm layer; its answers,
      // such as the setup's steps, do the rest (#238).
      alarms: Platform.isIOS ? IosAlarms() : AndroidAlarms(),
      photos: AndroidPhotos(),
      files: const AndroidFiles(),
      // Only Android lets an app be a printer (#293).
      printing: Platform.isIOS ? const NoPrinting() : const AndroidPrinting(),
      // Only Android's Autofill service is built (obf-1197).
      autofill: Platform.isIOS ? const NoAutofill() : const AndroidAutofill(),
      // Android's passkey provider alone is built (obf-1198).
      passkeys: Platform.isIOS ? const NoPasskeys() : const AndroidPasskeys(),
      voice: AndroidVoice(),
      context: const AndroidContext(),
      requests: AndroidCaptureRequests(),
      shortcuts: ChannelHomeShortcuts(),
      speech: AndroidSpeech(),
      ocr: const AndroidOcr(),
      calendar: const AndroidCalendar(),
      // Only Android's side of the contacts is built (obf-1242).
      contacts: Platform.isIOS ? const NoContacts() : const AndroidContacts(),
      mirror: const AndroidMirror(),
      appointments: const AndroidAppointments(),
      lock: const AndroidBiometrics(),
      secrets: const DeviceSecrets(),
      pairing: const AndroidPairing(),
      // Hosts only while the app is open on the iPhone (#240).
      sync: Platform.isIOS ? IosSync() : AndroidSync(),
      pairedHost: pairedHostingWith(legacy),
      folders: const AndroidFolders(),
      // The automatic sync in an isolate of its own, so the app keeps
      // drawing while it merges (#225).
      syncRunner: IsolateSyncRunner(
        path: path,
        open: openSafFolder,
        joining: pairedJoinWith(legacy),
        token: RootIsolateToken.instance,
      ),
      // The Agenda's reads and the alarms' plan there too, so the app
      // draws on while they read (#207).
      agendaReader: IsolateAgendaReader(path),
      // The first sync of a pairing there too, both ways, so the app does
      // not stop answering while it merges (obf-1163).
      join: (store, info, {required name}) =>
          isolatedPairJoin(store, path, info, name: name),
      hosting:
          (
            store, {
            required name,
            required ask,
            inviting,
            required onSession,
          }) => startPairingHost(
            store,
            name: name,
            ask: ask,
            inviting: inviting,
            onSession: onSession,
            merging: (request) => isolatedPairingServe(
              store,
              path,
              request,
              name: name,
              inviting: inviting,
            ),
          ),
      // The links between Notes there too, so a list draws on while they
      // are worked out (obf-1161).
      linkedFromReader: IsolateLinkedFromReader(path),
      // An Import there too, and deleting an Area, so the app stays
      // usable while they write (obf-1061, obf-1093).
      jobRunner: IsolateJobRunner(
        path: path,
        folders: const AndroidFolders(),
        token: RootIsolateToken.instance,
      ),
      bundles: AndroidBundles(),
      profile: AndroidProfile(),
      workDir: work.path,
      legacy: legacy,
      help: version == null
          ? null
          : HelpSetup(const BundledHelp(), version: version),
      // The screens explain themselves here only (obf-1043).
      spotlights: true,
      // And show each button tap (obf-1143).
      tapMarks: true,
      // And a tablet's sidebar from 700 dp wide (obf-1148).
      bigScreen: true,
      // The Dashboard is the start page (obf-1276).
      startOnDashboard: true,
    ),
  );
}

/// The background sync the periodic work starts in an engine of its own
/// while the app is closed (android/…/SyncWorker.kt): paired Devices,
/// hosted for and joined, the shared folder and the Mailbox (obf-1323),
/// the same store, the weekly Backup when it is due, the alarms armed
/// with the texts in the Device's language, and the work told when it is
/// over. A database a
/// newer version saved is left alone: nothing syncs. On the iPhone
/// BGTaskScheduler's task starts it the same way
/// (ios/Runner/BackgroundSync.swift), and it hosts nothing (#240).
@pragma('vm:entry-point')
Future<void> backgroundSyncMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sync = Platform.isIOS ? IosSync() : AndroidSync();
  try {
    final dir = await getApplicationSupportDirectory();
    final legacy = legacyDirsOf(dir);
    final Store store;
    try {
      store = Store.open('${dir.path}/oldbrainfix.db');
    } on StoreNeedsUpdate {
      return;
    }
    final alarms = AlarmSync(
      store: store,
      platform: Platform.isIOS ? IosAlarms() : AndroidAlarms(),
      wallClock: deviceWallClock,
    );
    try {
      final locale = basicLocaleListResolution(
        PlatformDispatcher.instance.locales,
        AppLocalizations.supportedLocales,
      );
      alarms.setTexts(lookupAppLocalizations(locale), locale.toString());
      await backgroundSync(
        store: store,
        platform: sync,
        alarms: alarms,
        name: await const AndroidPairing().deviceName(),
        folders: const AndroidFolders(),
        join: pairedJoinWith(legacy),
        host: pairedHostingWith(legacy),
        workDir: (await getTemporaryDirectory()).path,
        legacy: legacy,
        // The Mailbox too (obf-1323), waiting less on a silent server.
        mail: imapMailServerInBackground,
      );
    } finally {
      alarms.dispose();
      store.close();
    }
  } finally {
    await sync.finished();
  }
}

/// One fill of a Login into another app or a web page (obf-1197), in the
/// engine android/…/LoginFill.kt starts once the fingerprint or PIN was
/// given: the Logins for the form's app or page, locked Areas included,
/// handed over, the store closed again. A store not made yet is not made
/// here, and a database a newer version saved is left alone: both fill
/// nothing.
@pragma('vm:entry-point')
Future<void> autofillMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await answerAutofill(open: _openMadeStore);
}

/// One save of a password another app or a web page sent (obf-1263), in
/// the engine android/…/LoginFill.kt starts once the fingerprint or PIN
/// was given: the Login of that app or page changed, or a new one made,
/// the store closed again. A store not made yet is not made here, and a
/// database a newer version saved is left alone: both save nothing.
@pragma('vm:entry-point')
Future<void> autofillSaveMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await answerAutofillSave(open: _openMadeStore);
}

/// One step of the phone as a passkey provider (obf-1198), in the engine
/// android/…/PasskeyProvider.kt starts: the passkeys of a site listed
/// once the fingerprint or PIN was given, a sign-in, or a passkey made
/// into a Login, the store closed again. A store not made yet is not
/// made here, and a database a newer version saved is left alone: both
/// refuse.
@pragma('vm:entry-point')
Future<void> passkeyMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await answerPasskey(open: _openMadeStore);
}

/// The app's store for a fill or a passkey; null when none was made yet
/// or a newer version saved it.
Future<Store?> _openMadeStore() async {
  final dir = await getApplicationSupportDirectory();
  final path = '${dir.path}/oldbrainfix.db';
  if (!File(path).existsSync()) return null;
  try {
    return Store.open(path);
  } on StoreNeedsUpdate {
    return null;
  }
}
