import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/activity_icon.dart';
import 'package:oldbrainfix/src/alarm_platform.dart';
import 'package:oldbrainfix/src/alarm_sync.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/auto_sync.dart';
import 'package:oldbrainfix/src/conflicts_screen.dart';
import 'package:oldbrainfix/src/folder_platform.dart';
import 'package:oldbrainfix/src/photo_platform.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
import 'package:oldbrainfix/src/sync_platform.dart';
import 'package:oldbrainfix/src/sync_runner.dart';
import 'package:oldbrainfix/src/sync_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announced.dart';
import 'fake_alarms.dart';
import 'fake_photos.dart';
import 'folder_test.dart' show FakeFolders;

/// Discovery and the periodic work as the test says.
class FakeSync implements SyncPlatform {
  final _found = StreamController<FoundHost>.broadcast();
  final _wanted = StreamController<void>.broadcast();
  var discovering = false;
  bool? background;

  /// What a background look finds, and how long it was asked to look.
  var nearby = <FoundHost>[];
  Duration? looked;

  void find(FoundHost host) => _found.add(host);
  void want() => _wanted.add(null);

  @override
  Stream<FoundHost> get found => _found.stream;

  @override
  Stream<void> get wanted => _wanted.stream;

  @override
  Future<void> startDiscovery() async => discovering = true;

  @override
  Future<void> stopDiscovery() async => discovering = false;

  @override
  Future<List<FoundHost>> discover(Duration within) async {
    looked = within;
    return nearby;
  }

  /// Whether the background work runs for a shared folder too.
  bool? folderBackground;

  /// Whether the Device is on Wi-Fi or Ethernet.
  var localNetwork = true;

  @override
  Future<void> setBackground(bool on, {bool folder = false}) async {
    background = on;
    folderBackground = folder;
  }

  @override
  Future<bool> onLocalNetwork() async => localNetwork;

  /// The port the paired host is advertised on, while it is.
  int? advertised;

  /// How often the periodic work heard that its sync is over.
  var finishes = 0;

  /// The device id it is advertised under.
  String? advertisedAs;

  @override
  Future<void> advertise({required String device, required int port}) async {
    advertisedAs = device;
    advertised = port;
  }

  @override
  Future<void> unadvertise() async => advertised = null;

  @override
  Future<void> finished() async => finishes++;

  /// False as on the iPhone (#236).
  @override
  var hostsOutOfSight = true;
}

/// The paired host as the test says: started on a port, and the session
/// a paired Device's join would bring, handed in by the test.
class FakeHosts {
  var starts = 0;
  FakeHost? running;

  Future<PairedHosting> start(
    Store store, {
    required String name,
    required void Function(SyncSession session) onSession,
    PairedMerge? merging,
  }) async {
    starts++;
    return running = FakeHost(4700 + starts, onSession, merging);
  }
}

class FakeHost implements PairedHosting {
  @override
  final int port;
  final void Function(SyncSession session) onSession;
  final PairedMerge? merging;
  var stopped = false;

  FakeHost(this.port, this.onSession, this.merging);

  @override
  Future<void> stop() async => stopped = true;
}

/// Where a test's jobs run: here, the paired host's merges recorded.
class RecordingRunner extends InlineSyncRunner {
  final hosted = <(HostRequest, String)>[];

  RecordingRunner()
    : super(folders: const NoFolders(), joining: quickPairedSync);

  @override
  Future<(HostResponse, SyncSession?)> host(
    Store store,
    HostRequest request, {
    required String name,
  }) async {
    hosted.add((request, name));
    return (const HostResponse.status(204), null);
  }
}

void main() {
  // 09:00 on Saturday, 24 October 2026, on the test machine's clock.
  var now = DateTime(2026, 10, 24, 9);
  late Store phone;
  late Store desk;
  late FakeSync sync;
  final joined = <(String, int, String)>[];
  SyncFailure? failure;

  /// Holds the join until the test lets it go.
  Completer<void>? parked;

  /// One session between the phone and the desk, as LAN sync runs it.
  SyncSession session() {
    final done = answerSync(
      desk,
      syncRequest(phone, desk.versionVector(), name: 'Pixel'),
      name: 'Desk',
    )!;
    return applyAnswer(phone, done.answer);
  }

  /// Whether a join finds entries to exchange (obf-1368).
  var moves = true;

  /// The automatic sync, run against [desk] without the network.
  Future<SyncResult> join(
    Store store,
    PairedDevice device, {
    required String host,
    required int port,
    required String name,
    void Function()? moving,
  }) async {
    joined.add((host, port, name));
    if (moves && failure == null) moving?.call();
    if (parked case final held?) await held.future;
    if (failure case final failed?) throw SyncException(failed);
    return SyncResult(
      session: session(),
      entriesSent: 0,
      blobsSent: 0,
      blobsReceived: 0,
    );
  }

  void pairDesk() => phone.rememberDevice(
    PairedDevice(
      id: desk.deviceId,
      name: 'Desk',
      fingerprint: 'ab' * 32,
      host: '192.168.1.5',
      port: 4000,
      lastSync: DateTime.utc(2026, 10, 24, 6),
    ),
  );

  AutoSync autoSync() => AutoSync(
    store: phone,
    platform: sync,
    deviceName: () async => 'Pixel',
    join: join,
    clock: () => now,
  );

  AutoSync hostingAutoSync(FakeHosts hosts) => AutoSync(
    store: phone,
    platform: sync,
    deviceName: () async => 'Pixel',
    join: join,
    clock: () => now,
    host: hosts.start,
  );

  AlarmSync alarmSync() {
    final armed = AlarmSync(
      store: phone,
      platform: FakeAlarms(),
      wallClock: deviceWallClock,
    );
    addTearDown(armed.dispose);
    armed.setTexts(lookupAppLocalizations(const Locale('en')), 'en');
    return armed;
  }

  /// Lets [by] pass on the clock and the timers alike.
  Future<void> wait(WidgetTester tester, Duration by) async {
    now = now.add(by);
    await tester.pump(by);
  }

  /// Discovery hears the desk where it was last.
  void hearDesk() => sync.find(FoundHost(desk.deviceId, '192.168.1.5', 4000));

  /// Lets the minute to the next round pass (obf-1365).
  Future<void> nextRound(WidgetTester tester) =>
      wait(tester, AutoSyncSchedule.every);

  setUp(() {
    now = DateTime(2026, 10, 24, 9);
    phone = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    desk = Store.inMemory(clock: () => now);
    sync = FakeSync();
    joined.clear();
    failure = null;
    parked = null;
    moves = true;
  });
  tearDown(() {
    phone.close();
    desk.close();
  });

  group('the Sync page', () {
    testWidgets('a paired computer syncs on its own until switched off', (
      tester,
    ) async {
      pairDesk();
      final auto = autoSync();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => PhotoScope(
            photos: FakePhotos(),
            bytes: (_) => null,
            child: AutoSyncScope(
              sync: auto,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: SyncScreen(store: phone),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('sync on their own'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Desk'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Desk'), findsOneWidget);
      expect(find.textContaining('synced 3 hours ago'), findsOneWidget);
      final toggle = find.byKey(ValueKey('auto-${desk.deviceId}'));
      await tester.scrollUntilVisible(
        toggle,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(toggle).value, isTrue);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(phone.autoSyncOn(desk.deviceId), isFalse);
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(sync.background, isFalse, reason: 'nobody to sync with');

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(phone.autoSyncOn(desk.deviceId), isTrue);
      expect(sync.background, isTrue);
      auto.dispose();
    });
  });

  group('a paired Device\'s row (obf-1298)', () {
    Future<void> showSync(WidgetTester tester, AutoSync auto) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => PhotoScope(
            photos: FakePhotos(),
            bytes: (_) => null,
            child: AutoSyncScope(
              sync: auto,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: SyncScreen(store: phone),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('says whether it is found and when it synced, and syncs '
        'now while found, its switch off', (tester) async {
      pairDesk();
      phone.setAutoSync(desk.deviceId, false);
      final auto = autoSync();
      await showSync(tester, auto);
      final button = find.byKey(ValueKey('sync-now-${desk.deviceId}'));
      await tester.scrollUntilVisible(
        button,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Not found · synced 3 hours ago'), findsOneWidget);
      expect(tester.widget<TextButton>(button).onPressed, isNull);

      sync.find(FoundHost(desk.deviceId, '192.168.1.7', 4001));
      await tester.pumpAndSettle();
      expect(find.text('Reachable · synced 3 hours ago'), findsOneWidget);
      expect(joined, isEmpty, reason: 'its switch is off');
      expect(tester.widget<TextButton>(button).onPressed, isNotNull);

      parked = Completer<void>();
      await tester.tap(button);
      await tester.pump();
      expect(joined, [('192.168.1.7', 4001, 'Pixel')]);
      expect(find.text('Syncing…'), findsOneWidget);
      expect(tester.widget<TextButton>(button).onPressed, isNull);
      parked!.complete();
      parked = null;
      await tester.pumpAndSettle();
      expect(Notes(phone).all(), isEmpty);
      expect(find.text('Sync now'), findsWidgets);
      expect(auto.asked(desk.deviceId), isFalse);

      // Gone from the network: a join reaches it nowhere.
      failure = SyncFailure.unreachable;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(joined, hasLength(3), reason: 'where found, then where last');
      expect(find.text('Not found · synced 3 hours ago'), findsOneWidget);
      expect(tester.widget<TextButton>(button).onPressed, isNull);
      auto.dispose();
    });

    testWidgets('a Device that just synced is reachable without discovery', (
      tester,
    ) async {
      pairDesk();
      now = DateTime.utc(2026, 10, 24, 6, 1);
      final auto = autoSync();
      final device = phone.pairedDevice(desk.deviceId)!;
      expect(auto.reachable(device), isTrue);
      now = DateTime.utc(2026, 10, 24, 6, 2);
      expect(auto.reachable(device), isFalse);
      auto.dispose();
    });

    testWidgets('a Device that answered and refused stays reachable; one '
        'paused lets its Sync now go', (tester) async {
      pairDesk();
      phone.setAutoSync(desk.deviceId, false);
      final auto = autoSync();
      final device = phone.pairedDevice(desk.deviceId)!;
      sync.find(FoundHost(desk.deviceId, '192.168.1.7', 4001));
      await tester.pump();
      expect(auto.reachable(device), isTrue);
      failure = SyncFailure.declined;
      auto.syncNow(desk.deviceId);
      await tester.pump();
      expect(joined, hasLength(2), reason: 'where found, then where last');
      expect(auto.reachable(device), isTrue);
      parked = Completer<void>();
      auto.syncNow(desk.deviceId);
      expect(auto.asked(desk.deviceId), isTrue);
      auto.pause(desk.deviceId);
      expect(auto.asked(desk.deviceId), isFalse);
      parked!.complete();
      parked = null;
      await tester.pump();
      auto.dispose();
    });

    test('says when it last synced in minutes, hours, then days', () {
      final en = lookupAppLocalizations(const Locale('en'));
      final de = lookupAppLocalizations(const Locale('de'));
      final at = DateTime(2026, 12, 13, 9, 30);
      String said(DateTime last) => syncedAgo(en, last, at);
      expect(said(at), 'synced just now');
      expect(said(DateTime(2026, 12, 13, 9, 29)), 'synced 1 min ago');
      expect(said(DateTime(2026, 12, 13, 9, 25)), 'synced 5 min ago');
      expect(said(DateTime(2026, 12, 13, 8, 30)), 'synced 1 hour ago');
      expect(said(DateTime(2026, 12, 13, 0, 10)), 'synced 9 hours ago');
      // Before midnight is yesterday, however few hours ago.
      expect(said(DateTime(2026, 12, 12, 23)), 'synced yesterday');
      expect(said(DateTime(2026, 12, 10, 12)), 'synced 3 days ago');
      expect(
        syncedAgo(de, DateTime(2026, 12, 12, 23), at),
        'gestern synchronisiert',
      );
      expect(
        syncedAgo(de, DateTime(2026, 12, 13, 9, 25), at),
        'vor 5 Min. synchronisiert',
      );
    });
  });

  group('while the app is open', () {
    testWidgets('a sync that ends after it was stopped and its store '
        'closed writes nothing there (obf-1059)', (tester) async {
      pairDesk();
      failure = SyncFailure.updateThere;
      parked = Completer<void>();
      final auto = autoSync()..shown();
      hearDesk();
      await nextRound(tester);
      expect(joined, hasLength(1));
      auto.dispose();
      phone.close();
      parked!.complete();
      parked = null;
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('showing syncs nothing at once; a Device found is synced '
        'where it was found at the next round, then each minute '
        '(obf-1365)', (tester) async {
      pairDesk();
      Notes(desk).capture('From the desk');
      final auto = autoSync();
      auto.shown();
      await tester.pump();
      expect(joined, isEmpty);
      expect(sync.discovering, isTrue);
      expect(sync.background, isTrue);

      sync.find(FoundHost(desk.deviceId, '192.168.1.9', 4100));
      await tester.pump();
      expect(joined, isEmpty, reason: 'not at once');
      // Somebody else's host is none of its business.
      sync.find(const FoundHost('stranger', '192.168.1.7', 4000));
      await wait(tester, const Duration(seconds: 59));
      expect(joined, isEmpty);
      await wait(tester, const Duration(seconds: 1));
      expect(joined, [('192.168.1.9', 4100, 'Pixel')]);
      expect(Notes(phone).all().map((n) => n.text), ['From the desk']);

      await nextRound(tester);
      expect(joined, hasLength(2));
      // Coming back within the minute keeps the round where it was.
      auto.hidden();
      await wait(tester, const Duration(seconds: 30));
      auto.shown();
      await tester.pump();
      expect(joined, hasLength(2));
      auto.dispose();
    });

    testWidgets('a Device discovery did not find is not tried, at its '
        'address by hand or where it was last (obf-1365)', (tester) async {
      pairDesk();
      phone.setHandAddress(desk.deviceId, 'desk.tail1234.ts.net:4711');
      final auto = autoSync();
      auto.shown();
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await nextRound(tester);
      }
      expect(joined, isEmpty);
      auto.dispose();
    });

    testWidgets('a Device found that does not answer is tried once, then '
        'only when discovery hears it again (obf-1365)', (tester) async {
      pairDesk();
      failure = SyncFailure.unreachable;
      final auto = autoSync();
      auto.shown();
      hearDesk();
      await nextRound(tester);
      expect(joined, hasLength(1));
      await nextRound(tester);
      expect(joined, hasLength(1));

      failure = null;
      sync.find(FoundHost(desk.deviceId, '192.168.1.9', 4100));
      await nextRound(tester);
      expect(joined.last, ('192.168.1.9', 4100, 'Pixel'));
      expect(joined, hasLength(2));
      auto.dispose();
    });

    testWidgets('a change here waits for the next round (obf-1365)', (
      tester,
    ) async {
      pairDesk();
      final auto = autoSync();
      auto.shown();
      hearDesk();
      await nextRound(tester);
      expect(joined, hasLength(1));

      Notes(phone).capture('One');
      await wait(tester, const Duration(seconds: 10));
      expect(joined, hasLength(1));
      await wait(tester, const Duration(seconds: 50));
      expect(joined, hasLength(2));
      expect(Notes(desk).all().map((n) => n.text), ['One']);
      auto.dispose();
    });

    testWidgets('away from Wi-Fi, a Device found is not tried (obf-1365)', (
      tester,
    ) async {
      pairDesk();
      final auto = autoSync();
      auto.shown();
      hearDesk();
      sync.localNetwork = false;
      for (var i = 0; i < 3; i++) {
        await nextRound(tester);
      }
      expect(joined, isEmpty);
      sync.localNetwork = true;
      await nextRound(tester);
      expect(joined, hasLength(1));
      auto.dispose();
    });

    testWidgets('leaving writes what changed here into the shared folder, '
        'tries no Device and stops looking (obf-1366)', (tester) async {
      pairDesk();
      // The keys the folder needs, as Pairing hands them over.
      session();
      final folders = FakeFolders();
      phone.chooseSyncFolder('content://tree/x');
      final auto = AutoSync(
        store: phone,
        platform: sync,
        deviceName: () async => 'Pixel',
        join: join,
        folders: folders,
        clock: () => now,
      );
      auto.shown();
      await tester.pump();
      final before = joined.length;
      Notes(phone).capture('Just before leaving');
      auto.hidden();
      await tester.pump();
      expect(joined, hasLength(before));
      await folderSync(desk, folders.folder);
      expect(
        Notes(desk).all().map((n) => n.text),
        contains('Just before leaving'),
      );
      expect(sync.discovering, isFalse);
      // Nothing more until the app shows again.
      await wait(tester, const Duration(minutes: 5));
      expect(joined, hasLength(before));
      auto.dispose();
    });

    testWidgets('a computer switched off, or one that never hosted, is left '
        'alone', (tester) async {
      pairDesk();
      phone.setAutoSync(desk.deviceId, false);
      phone.rememberDevice(
        PairedDevice(
          id: 'joined-only',
          name: 'Laptop',
          fingerprint: '',
          host: '192.168.1.6',
          port: 4000,
          lastSync: DateTime.utc(2026),
        ),
      );
      final auto = autoSync();
      auto.shown();
      hearDesk();
      sync.find(const FoundHost('joined-only', '192.168.1.6', 4000));
      await tester.pump();
      Notes(phone).capture('Stays here');
      await wait(tester, const Duration(minutes: 2));
      expect(joined, isEmpty);
      expect(sync.background, isFalse);
      auto.dispose();
    });
  });

  testWidgets('says whom each sync running now is with, and since when '
      '(obf-1324)', (tester) async {
    pairDesk();
    parked = Completer<void>();
    final auto = autoSync()..shown();
    hearDesk();
    await nextRound(tester);
    expect(joined, hasLength(1));
    expect([for (final w in auto.syncingWith.value) w.id], [desk.deviceId]);
    expect(auto.syncingWith.value.single.since, isNotNull);
    parked!.complete();
    parked = null;
    await tester.pump();
    expect(auto.syncingWith.value, isEmpty);
    auto.dispose();
  });

  testWidgets('a join shows as a sync running only while entries move, '
      'since they do (obf-1368)', (tester) async {
    pairDesk();
    final auto = autoSync()..shown();
    hearDesk();
    // Nothing to exchange: reached, but no row.
    moves = false;
    parked = Completer<void>();
    await nextRound(tester);
    expect(joined, hasLength(1));
    expect(auto.syncingWith.value, isEmpty);
    expect(auto.syncing.value, isFalse);
    parked!.complete();
    parked = null;
    await tester.pump();

    // Not there: no row either.
    failure = SyncFailure.unreachable;
    moves = true;
    await nextRound(tester);
    expect(joined, hasLength(2));
    expect(auto.syncingWith.value, isEmpty);

    // Entries move: the row says since when.
    failure = null;
    hearDesk();
    parked = Completer<void>();
    await nextRound(tester);
    final since = now;
    expect(joined, hasLength(3));
    expect(auto.syncingWith.value.single.since, since);
    parked!.complete();
    parked = null;
    await tester.pump();
    expect(auto.syncingWith.value, isEmpty);
    auto.dispose();
  });

  group('paused and aborted on the page Running (obf-1078, obf-1325)', () {
    testWidgets('Pause lets the round under way end; then nothing syncs '
        'with that Device on its own until Resume', (tester) async {
      pairDesk();
      parked = Completer<void>();
      final auto = autoSync()..shown();
      hearDesk();
      await nextRound(tester);
      expect(joined, hasLength(1));
      expect(auto.syncing.value, isTrue);
      auto.pause(desk.deviceId);
      expect(auto.held, {desk.deviceId});
      parked!.complete();
      parked = null;
      await tester.pump();
      expect(auto.syncing.value, isFalse);

      await wait(tester, const Duration(minutes: 3));
      Notes(phone).capture('Meanwhile');
      await wait(tester, const Duration(seconds: 10));
      auto.shown();
      await tester.pump();
      expect(joined, hasLength(1));

      auto.resume(desk.deviceId);
      await tester.pump();
      expect(auto.held, isEmpty);
      expect(joined, hasLength(2));
      auto.dispose();
    });

    testWidgets('Abort stops the syncs with that Device until Sync now, '
        'without Resume', (tester) async {
      pairDesk();
      parked = Completer<void>();
      final auto = autoSync()..shown();
      hearDesk();
      await nextRound(tester);
      auto.abort(desk.deviceId);
      expect(auto.stopped, {desk.deviceId});
      auto.resume(desk.deviceId);
      expect(auto.stopped, {desk.deviceId}, reason: 'no Resume after Abort');
      parked!.complete();
      parked = null;
      await tester.pump();

      await wait(tester, const Duration(minutes: 3));
      auto.shown();
      await tester.pump();
      expect(joined, hasLength(1));

      auto.syncNow(desk.deviceId);
      await tester.pump();
      expect(auto.stopped, isEmpty);
      expect(joined, hasLength(2));
      auto.dispose();
    });

    testWidgets('a paired Device asking is told to come back later', (
      tester,
    ) async {
      pairDesk();
      final hosts = FakeHosts();
      final runner = RecordingRunner();
      final auto = AutoSync(
        store: phone,
        platform: sync,
        deviceName: () async => 'Pixel',
        join: join,
        clock: () => now,
        host: hosts.start,
        runner: runner,
      );
      auto.shown();
      await tester.pump();
      auto.pause(desk.deviceId);
      final request = HostRequest(
        method: 'POST',
        path: '/sync',
        headers: {deviceHeader: desk.deviceId},
        body: Uint8List(0),
      );
      final other = HostRequest(
        method: 'POST',
        path: '/sync',
        headers: {deviceHeader: 'another'},
        body: Uint8List(0),
      );
      final (served, _) = await hosts.running!.merging!(other);
      expect(served.status, 204, reason: 'only the paused Device waits');
      runner.hosted.clear();
      final (response, session) = await hosts.running!.merging!(request);
      expect(response.status, 503);
      expect(session, isNull);
      expect(runner.hosted, isEmpty);

      auto.resume(desk.deviceId);
      final (again, _) = await hosts.running!.merging!(request);
      expect(again.status, 204);
      expect(runner.hosted, hasLength(1));
      auto.dispose();
    });
  });

  group('hosting while the app is open', () {
    testWidgets('hosts for paired Devices while it shows, says so on the '
        'network, and stops on leaving', (tester) async {
      pairDesk();
      final hosts = FakeHosts();
      final auto = hostingAutoSync(hosts);
      auto.shown();
      await tester.pump();
      expect(hosts.starts, 1);
      expect(sync.advertised, 4701);
      expect(sync.advertisedAs, phone.deviceId);
      auto.devicesChanged();
      await tester.pump();
      expect(hosts.starts, 1, reason: 'one host at a time');

      auto.hidden();
      await tester.pump();
      expect(hosts.running?.stopped, isTrue);
      expect(sync.advertised, isNull);

      // Nobody syncs on their own any more: nothing to host for.
      phone.setAutoSync(desk.deviceId, false);
      auto.shown();
      await tester.pump();
      expect(hosts.starts, 1);
      auto.dispose();
    });

    testWidgets('a joiner\'s /sync merges where the runner runs the joins '
        '(#225)', (tester) async {
      pairDesk();
      final hosts = FakeHosts();
      final runner = RecordingRunner();
      final auto = AutoSync(
        store: phone,
        platform: sync,
        deviceName: () async => 'Pixel',
        join: join,
        clock: () => now,
        host: hosts.start,
        runner: runner,
      );
      auto.shown();
      await tester.pump();
      final request = HostRequest(
        method: 'POST',
        path: '/sync',
        body: Uint8List(0),
      );
      final (response, session) = await hosts.running!.merging!(request);
      expect(response.status, 204);
      expect(session, isNull);
      expect(runner.hosted.single.$1, same(request));
      expect(runner.hosted.single.$2, 'Pixel');
      auto.dispose();
    });

    testWidgets('away from Wi-Fi, nothing is hosted', (tester) async {
      pairDesk();
      sync.localNetwork = false;
      final hosts = FakeHosts();
      final auto = hostingAutoSync(hosts);
      auto.shown();
      await tester.pump();
      expect(hosts.starts, 0);
      expect(sync.advertised, isNull);
      auto.dispose();
    });

    testWidgets('the periodic work out of sight hosts and looks for its '
        'window, tries again, then says it is over', (tester) async {
      pairDesk();
      final hosts = FakeHosts();
      final auto = hostingAutoSync(hosts);
      auto.shown();
      await tester.pump();
      auto.hidden();
      await tester.pump();
      failure = SyncFailure.unreachable;

      sync.want();
      await tester.pump();
      expect(hosts.starts, 2);
      expect(sync.advertised, 4702);
      expect(sync.discovering, isTrue);
      expect(joined, isEmpty, reason: 'nobody found yet');

      // Joined where discovery finds it, at the next try.
      hearDesk();
      await wait(tester, retryEvery + const Duration(seconds: 1));
      expect(joined, hasLength(1));
      await wait(tester, retryEvery + const Duration(seconds: 1));
      expect(joined, hasLength(1), reason: 'not there: not again');
      hearDesk();
      await wait(tester, retryEvery + const Duration(seconds: 1));
      expect(joined, hasLength(2), reason: 'heard again');
      expect(sync.finishes, 0);

      await wait(tester, hostWindow);
      expect(sync.finishes, 1);
      expect(hosts.running?.stopped, isTrue);
      expect(sync.advertised, isNull);
      expect(sync.discovering, isFalse);
      auto.dispose();
    });

    testWidgets('the window ends once every Device synced, also by joining '
        'this one', (tester) async {
      pairDesk();
      final hosts = FakeHosts();
      final auto = hostingAutoSync(hosts);
      failure = SyncFailure.unreachable;
      sync.want();
      await tester.pump();
      expect(hosts.starts, 1);
      hosts.running?.onSession(session());
      await wait(tester, const Duration(seconds: 1));
      expect(sync.finishes, 1);
      expect(hosts.running?.stopped, isTrue);
      auto.dispose();
    });

    testWidgets('while it shows, the periodic work is told at once', (
      tester,
    ) async {
      pairDesk();
      final hosts = FakeHosts();
      final auto = hostingAutoSync(hosts);
      auto.shown();
      await tester.pump();
      sync.want();
      await tester.pump();
      expect(sync.finishes, 1);
      expect(hosts.starts, 1);
      expect(hosts.running?.stopped, isFalse);
      auto.dispose();
    });
  });

  group('on the iPhone, hosting only while the app is open (#240)', () {
    testWidgets('the periodic work out of sight joins once without '
        'hosting, then says it is over', (tester) async {
      pairDesk();
      sync.hostsOutOfSight = false;
      final hosts = FakeHosts();
      final auto = hostingAutoSync(hosts);
      auto.shown();
      await tester.pump();
      expect(hosts.starts, 1, reason: 'hosts while it shows');
      auto.hidden();
      await tester.pump();
      expect(hosts.running?.stopped, isTrue, reason: 'stops on leaving');
      expect(sync.advertised, isNull);
      final before = joined.length;
      failure = SyncFailure.unreachable;
      parked = Completer<void>();
      hearDesk();

      sync.want();
      await tester.pump();
      expect(hosts.starts, 1, reason: 'no host out of sight');
      expect(sync.advertised, isNull);
      expect(joined, hasLength(before + 1));
      expect(sync.finishes, 0, reason: 'the join still runs');

      parked?.complete();
      await wait(tester, const Duration(milliseconds: 200));
      expect(sync.finishes, 1);
      await wait(tester, retryEvery + const Duration(seconds: 1));
      expect(joined, hasLength(before + 1), reason: 'not tried again');
      expect(sync.discovering, isFalse);
      auto.dispose();
    });
  });

  group('the whole app', () {
    late Announcements announcements;
    setUp(() => announcements = Announcements());

    Future<void> start(WidgetTester tester) async {
      await tester.pumpWidget(
        OldBrainFixApp(
          store: phone,
          announcements: announcements,
          sync: sync,
          autoJoin: join,
        ),
      );
      await tester.pumpAndSettle();
    }

    /// The same Note edited apart on both Devices.
    String editApart() {
      final note = Notes(desk).capture('nees mor sauce');
      session();
      Notes(phone).edit(note.id, 'From the phone');
      Notes(desk).edit(note.id, 'Edited at the desk');
      return note.id;
    }

    const found =
        'Something was changed on both Devices. Tap to pick which version '
        'stays.';

    testWidgets('Conflicts a sync brought are announced at the top and lead '
        'to them', (tester) async {
      pairDesk();
      editApart();
      await start(tester);
      hearDesk();
      await nextRound(tester);
      await tester.pumpAndSettle();
      expect(joined, hasLength(1));
      expect(announcements.visible, found);
      await tester.tap(find.text(found));
      await tester.pumpAndSettle();
      expect(find.byType(ConflictsScreen), findsOneWidget);
      expect(find.text('Edited at the desk'), findsOneWidget);
    });

    testWidgets('a computer that needs an update is announced at the top '
        'once, not at every try (ADR 0019)', (tester) async {
      pairDesk();
      failure = SyncFailure.updateThere;
      await start(tester);
      hearDesk();
      await nextRound(tester);
      await tester.pumpAndSettle();
      expect(joined, hasLength(1));
      // Which Device behind the tap.
      await expectFailureAnnounced(
        tester,
        announcements,
        'An update is needed to sync.',
        title: 'Update needed',
        cause:
            'Old Brain Fix on Desk needs an update to sync with this Device.',
        fix:
            'Install the latest Old Brain Fix on the Device named, then sync '
            'again.',
      );
      // The next round tries again.
      await nextRound(tester);
      await tester.pumpAndSettle();
      expect(joined, hasLength(2), reason: 'tried again');
      expect(announcements.visible, isNull);
    });

    testWidgets('a Restart stops the run that crashed before its store '
        'closes: nothing reads the closed store (obf-1059)', (tester) async {
      pairDesk();
      final runStop = RunStop();
      await tester.pumpWidget(
        OldBrainFixApp(
          store: phone,
          runStop: runStop,
          announcements: announcements,
          sync: sync,
          autoJoin: join,
        ),
      );
      await tester.pumpAndSettle();
      hearDesk();
      await nextRound(tester);
      expect(joined, hasLength(1));
      final before = joined.length;
      // The crashed run's screens stay up, as when taking them down
      // failed; Restart stops it and closes its store.
      runStop.stop();
      phone.close();
      // The periodic work and discovery speak, the app goes away and
      // comes back, its timers come due, the Agenda's at midnight too.
      sync
        ..want()
        ..find(FoundHost(desk.deviceId, '192.168.1.9', 4100));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await wait(tester, const Duration(hours: 16));
      expect(tester.takeException(), isNull);
      expect(joined, hasLength(before), reason: 'the stopped run syncs not');
    });

    testWidgets('a setting a newer version saved is kept and said once '
        '(ADR 0034)', (tester) async {
      const later = '{"generation":3,"v":2}';
      phone
        ..setLocalSetting('folderRead:x', later)
        ..forgetFolderReads();
      expect(phone.localSetting('folderRead:x'), later);
      await start(tester);
      await expectFailureAnnounced(
        tester,
        announcements,
        'An update of Old Brain Fix is needed.',
        title: 'Update needed',
        cause:
            'A setting a newer Old Brain Fix saved on this Device is kept as '
            'it is.',
        fix: 'Install the latest Old Brain Fix on this Device.',
      );
    });

    testWidgets('while a sync runs, a ring turns at the right end of the bar '
        'and goes when it ends; a screen reader hears "Syncing" once (#225, '
        'obf-1326)', (tester) async {
      final spoken = <String>[];
      tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (
            message,
          ) async {
            final data = (message as Map)['data'] as Map?;
            if (message['type'] == 'announce') {
              spoken.add('${data?['message']}');
            }
            return null;
          });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockDecodedMessageHandler<dynamic>(
              SystemChannels.accessibility,
              null,
            ),
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      pairDesk();
      parked = Completer<void>();
      await tester.pumpWidget(
        OldBrainFixApp(
          store: phone,
          announcements: announcements,
          sync: sync,
          autoJoin: join,
        ),
      );
      await tester.pump();
      hearDesk();
      await nextRound(tester);
      await tester.pump();
      expect(joined, hasLength(1));
      final moving = find.byKey(const Key('activityMoving'));
      expect(moving, findsOneWidget);
      // The last of the Agenda's bar, right of all its buttons.
      final bar = find.byType(AppBar);
      expect(tester.widget<AppBar>(bar).actions!.last, isA<ActivityIcon>());
      final icon = tester.getRect(find.byKey(const Key('activityIcon')));
      for (final button
          in find
              .descendant(of: bar, matching: find.byType(IconButton))
              .evaluate()) {
        expect(
          tester.getRect(find.byWidget(button.widget)).right,
          lessThanOrEqualTo(icon.left + 0.01),
        );
      }
      // It turns while the app keeps drawing.
      double turns() => tester.widget<RotationTransition>(moving).turns.value;
      final before = turns();
      await tester.pump(activityTurn ~/ 4);
      expect(turns(), isNot(before));
      expect(spoken, ['Syncing…']);
      parked!.complete();
      parked = null;
      await tester.pumpAndSettle();
      expect(moving, findsNothing);
      // Idle, the bar has no icon and no room for it.
      expect(find.byKey(const Key('activityIcon')), findsNothing);
      // The next sync shows the ring again, but says nothing.
      parked = Completer<void>();
      await nextRound(tester);
      await tester.pump();
      expect(joined, hasLength(2));
      expect(moving, findsOneWidget);
      parked!.complete();
      await tester.pumpAndSettle();
      expect(moving, findsNothing);
      expect(spoken, ['Syncing…']);
    });

    testWidgets('with "remove animations" the ring stands still (#225, '
        'obf-1326)', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      pairDesk();
      parked = Completer<void>();
      await tester.pumpWidget(
        OldBrainFixApp(
          store: phone,
          announcements: announcements,
          sync: sync,
          autoJoin: join,
        ),
      );
      await tester.pump();
      hearDesk();
      await nextRound(tester);
      await tester.pump();
      expect(find.byKey(const Key('activityMoving')), findsNothing);
      final still = find.byKey(const Key('activityStill'));
      expect(still, findsOneWidget);
      expect(tester.getRect(still).width, activityRingSize);
      parked!.complete();
      await tester.pumpAndSettle();
      expect(still, findsNothing);
    });

    testWidgets('Conflicts a background sync brought are announced when the '
        'app opens', (tester) async {
      editApart();
      session();
      phone.conflictsArrived = true;
      await start(tester);
      expect(joined, isEmpty);
      expect(announcements.visible, found);
      expect(phone.conflictsArrived, isFalse);
    });
  });

  group('in the background', () {
    testWidgets('a Done tapped here goes out, and a Done on the computer '
        'silences the alarm here', (tester) async {
      final pills = Routines(phone).create(
        'pills',
        Schedule(
          start: Day(2026, 10, 1),
          times: [ClockTime(8, 0), ClockTime(20, 0)],
          rule: Recurrence.parse('FREQ=DAILY'),
        ),
      );
      pairDesk();
      session();
      final alarms = FakeAlarms();
      final tapped = DateTime.utc(2026, 10, 24, 6, 30);
      alarms.pending.add(DoneTapped(3, pills.id, '2026-10-24T08:00', tapped));
      Alarms(desk).applyDone(pills.id, '2026-10-24T20:00', now.toUtc());
      sync.nearby = [FoundHost(desk.deviceId, '192.168.1.9', 4100)];
      final armed = AlarmSync(
        store: phone,
        platform: alarms,
        wallClock: deviceWallClock,
      );
      addTearDown(armed.dispose);
      armed.setTexts(lookupAppLocalizations(const Locale('en')), 'en');

      await backgroundSync(
        store: phone,
        platform: sync,
        alarms: armed,
        name: 'Pixel',
        join: join,
      );
      expect(joined, [('192.168.1.9', 4100, 'Pixel')]);
      final today = Day(2026, 10, 24);
      expect(
        Routines(desk)
            .byId(pills.id)
            ?.doneAt(Occurrence(today, ClockTime(8, 0))),
        tapped,
      );
      expect(alarms.acknowledged, 3);
      expect(
        alarms.ids.where((id) => id.contains('@2026-10-24T')),
        isEmpty,
        reason: 'both of today are Done',
      );
      expect(alarms.ids.first, 'occurrence:${pills.id}@2026-10-25T08:00');
      expect(phone.conflictsArrived, isFalse);
    });

    testWidgets('Conflicts it brought wait for the app; a computer that is '
        'not there is no trouble', (tester) async {
      pairDesk();
      final note = Notes(desk).capture('nees mor sauce');
      session();
      Notes(phone).edit(note.id, 'From the phone');
      Notes(desk).edit(note.id, 'Edited at the desk');
      final armed = AlarmSync(
        store: phone,
        platform: FakeAlarms(),
        wallClock: deviceWallClock,
      );
      addTearDown(armed.dispose);
      armed.setTexts(lookupAppLocalizations(const Locale('en')), 'en');
      // Not found: not tried where it was last (obf-1365).
      await backgroundSync(
        store: phone,
        platform: sync,
        alarms: armed,
        name: 'Pixel',
        join: join,
        window: Duration.zero,
      );
      expect(joined, isEmpty);
      sync.nearby = [FoundHost(desk.deviceId, '192.168.1.5', 4000)];
      await backgroundSync(
        store: phone,
        platform: sync,
        alarms: armed,
        name: 'Pixel',
        join: join,
      );
      expect(joined.single.$1, '192.168.1.5', reason: 'where it was found');
      expect(phone.conflictsArrived, isTrue);

      failure = SyncFailure.unreachable;
      await backgroundSync(
        store: phone,
        platform: sync,
        alarms: armed,
        name: 'Pixel',
        join: join,
        window: Duration.zero,
      );
      expect(joined, hasLength(2));
    });
  });

  group('hosting in the background', () {
    testWidgets('hosts for its window, tries again, and stops once every '
        'Device synced', (tester) async {
      pairDesk();
      sync.nearby = [FoundHost(desk.deviceId, '192.168.1.5', 4000)];
      final hosts = FakeHosts();
      failure = SyncFailure.unreachable;
      final run = backgroundSync(
        store: phone,
        platform: sync,
        alarms: alarmSync(),
        name: 'Pixel',
        join: join,
        host: hosts.start,
        clock: () => now,
      );
      await tester.pump();
      expect(sync.advertised, 4701);
      expect(sync.advertisedAs, phone.deviceId);
      expect(joined, hasLength(1));

      failure = null;
      await wait(tester, retryEvery);
      expect(joined, hasLength(2));
      await run;
      expect(hosts.running?.stopped, isTrue);
      expect(sync.advertised, isNull);
    });

    testWidgets('a Device that only joins this one is waited for until it '
        'did', (tester) async {
      phone.rememberDevice(
        PairedDevice(
          id: desk.deviceId,
          name: 'Tablet',
          fingerprint: '',
          host: null,
          port: null,
          lastSync: DateTime.utc(2026, 10, 24, 6),
        ),
      );
      final hosts = FakeHosts();
      var over = false;
      final run = backgroundSync(
        store: phone,
        platform: sync,
        alarms: alarmSync(),
        name: 'Pixel',
        join: join,
        host: hosts.start,
        clock: () => now,
      ).then((_) => over = true);
      await tester.pump();
      expect(joined, isEmpty, reason: 'nowhere to join it');
      await wait(tester, retryEvery);
      expect(over, isFalse);

      hosts.running?.onSession(session());
      await wait(tester, retryEvery);
      await run;
      expect(hosts.running?.stopped, isTrue);
    });

    testWidgets('gives up when the window is over', (tester) async {
      pairDesk();
      sync.nearby = [FoundHost(desk.deviceId, '192.168.1.5', 4000)];
      final hosts = FakeHosts();
      failure = SyncFailure.unreachable;
      var over = false;
      final run = backgroundSync(
        store: phone,
        platform: sync,
        alarms: alarmSync(),
        name: 'Pixel',
        join: join,
        host: hosts.start,
        clock: () => now,
      ).then((_) => over = true);
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await wait(tester, retryEvery);
      }
      await run;
      expect(over, isTrue);
      expect(joined, hasLength(9));
      expect(hosts.running?.stopped, isTrue);
      expect(sync.advertised, isNull);
    });
  });

  group('in the background on the iPhone (#240)', () {
    testWidgets('joins once and hosts nothing', (tester) async {
      pairDesk();
      sync.nearby = [FoundHost(desk.deviceId, '192.168.1.5', 4000)];
      sync.hostsOutOfSight = false;
      final hosts = FakeHosts();
      failure = SyncFailure.unreachable;
      await backgroundSync(
        store: phone,
        platform: sync,
        alarms: alarmSync(),
        name: 'Pixel',
        join: join,
        host: hosts.start,
        clock: () => now,
      );
      expect(hosts.starts, 0);
      expect(sync.advertised, isNull);
      expect(joined, hasLength(1));
    });
  });

  group('weekly Backups', () {
    const cheap = BackupKdf(memory: 64, iterations: 1);

    test('keep the background work on without a network, and one due is '
        'written when the app shows', () async {
      final folder = Directory.systemTemp.createTempSync('weekly_');
      addTearDown(() => folder.deleteSync(recursive: true));
      await setUpBackups(phone, 'correct horse', kdf: cheap);
      phone.backupFolder = folder.path;
      final auto = AutoSync(
        store: phone,
        platform: sync,
        deviceName: () async => 'Pixel',
        join: join,
        clock: () => now,
        folders: const NoFolders(),
        workDir: Directory.systemTemp.path,
      );
      addTearDown(auto.dispose);
      auto.devicesChanged();
      expect(sync.background, isTrue);
      expect(sync.folderBackground, isTrue);

      auto.shown();
      await auto.backUpWhenDue();
      expect(folder.listSync(), hasLength(1));
      expect(phone.lastBackup, now.toUtc());
    });

    test('the background work writes one when it is due, and only '
        'then', () async {
      final folder = Directory.systemTemp.createTempSync('weekly_');
      addTearDown(() => folder.deleteSync(recursive: true));
      await setUpBackups(phone, 'correct horse', kdf: cheap);
      phone.backupFolder = folder.path;
      final armed = AlarmSync(
        store: phone,
        platform: FakeAlarms(),
        wallClock: deviceWallClock,
      );
      addTearDown(armed.dispose);
      armed.setTexts(lookupAppLocalizations(const Locale('en')), 'en');
      Future<void> run() => backgroundSync(
        store: phone,
        platform: sync,
        alarms: armed,
        name: 'Pixel',
        join: join,
        workDir: Directory.systemTemp.path,
      );
      await run();
      expect(folder.listSync(), hasLength(1));
      now = now.add(const Duration(days: 3));
      await run();
      expect(folder.listSync(), hasLength(1));
      now = now.add(const Duration(days: 4));
      await run();
      expect(folder.listSync(), hasLength(2));
    });
  });
}
