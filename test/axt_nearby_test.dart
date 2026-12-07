import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/axt_nearby_screens.dart';
import 'package:oldbrainfix/src/imports_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_import.dart';
import 'fake_photos.dart';
import 'open_settings.dart';
import 'sync_test.dart' show FakePairing;

/// Apps nearby (obf-1033, ADR 0085): "Take from an app nearby" shows a
/// code, asks about an app it does not know and counts what came in;
/// "Send to an app nearby…" scans the other app's code and says how it
/// ended.
void main() {
  final now = DateTime.utc(2026, 12, 7, 8);
  late Store store;
  late Announcements announcements;
  late FakePhotos photos;
  late FakePairing pairing;

  setUp(() {
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    announcements = Announcements();
    photos = FakePhotos();
    pairing = FakePairing();
  });
  tearDown(() {
    store.close();
    announcements.dispose();
  });

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        announcements: announcements,
        photos: photos,
        pairing: pairing,
        folders: FakeImportFolders(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> push(WidgetTester tester, Widget page) async {
    final context = tester.element(find.byType(Navigator).first);
    unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
    );
    await tester.pumpAndSettle();
  }

  group('Take from an app nearby', () {
    testWidgets('stands on the Imports page', (tester) async {
      await start(tester);
      await openImports(tester);
      expect(find.byType(ImportsScreen), findsOneWidget);
      await tester.scrollUntilVisible(
        key('importNearby'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Take from an app nearby'), findsOneWidget);
    });

    testWidgets('shows the code, asks about an app it does not know, counts '
        'what came in, and Close ends listening', (tester) async {
      final taking = _FakeTaking();
      await start(tester);
      await push(
        tester,
        NearbyTakeScreen(store: store, open: (_) async => taking),
      );

      expect(key('nearby-qr'), findsOneWidget);
      expect(
        find.text(
          'Scan this code in the other app; its records come into Unsorted.',
        ),
        findsOneWidget,
      );
      expect(find.text('No records taken yet'), findsOneWidget);

      taking.controller.add(
        const AxtNearbyKeyUnknown(0, 'cat-a-log', '3F2A 91C0'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Take records from cat-a-log?'), findsOneWidget);
      expect(find.textContaining('3F2A 91C0'), findsOneWidget);
      await tap(tester, key('nearby-accept'));
      expect(taking.accepted, [0]);
      expect(taking.declined, isEmpty);

      taking
        ..taken = 2
        ..controller.add(const AxtNearbyTaken(0, 2));
      await tester.pumpAndSettle();
      expect(find.text('2 records taken'), findsOneWidget);

      await tap(tester, key('nearby-close'));
      expect(find.byType(NearbyTakeScreen), findsNothing);
      expect(taking.closed, isTrue);
    });

    testWidgets('a tap beside the question declines the app', (tester) async {
      final taking = _FakeTaking();
      await start(tester);
      await push(
        tester,
        NearbyTakeScreen(store: store, open: (_) async => taking),
      );
      taking.controller.add(const AxtNearbyKeyUnknown(1, null, '3F2A 91C0'));
      await tester.pumpAndSettle();
      expect(
        find.text('Take records from an app without a name?'),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();

      expect(key('nearby-ask'), findsNothing);
      expect(taking.declined, [1]);
      expect(taking.accepted, isEmpty);
    });

    testWidgets('a Device of the user\'s own is said at the top', (
      tester,
    ) async {
      final taking = _FakeTaking();
      await start(tester);
      await push(
        tester,
        NearbyTakeScreen(store: store, open: (_) async => taking),
      );
      taking.controller.add(const AxtNearbyOwnDevice(0));
      await tester.pumpAndSettle();
      expect(
        announcements.visible,
        'That was your own Device: nothing was taken.',
      );
    });
  });

  group('Send to an app nearby…', () {
    /// The All Notes list with its one card's ⋮ ▸ Share open.
    Future<void> shareGroup(WidgetTester tester) async {
      await tap(tester, find.byTooltip('Search and browse'));
      await tap(tester, find.byTooltip('All Notes'));
      await tap(tester, key('note-menu'));
      await tap(tester, key('note-group-share'));
    }

    testWidgets('stands after Export as AXT file… on a card, and a picture '
        'without an app\'s code is refused at the top with why', (
      tester,
    ) async {
      Notes(store).capture('Pills at 8');
      photos.nextPhoto = onePixelPng;
      pairing.code = 'not a code';
      await start(tester);
      await shareGroup(tester);
      final axt = tester.getTopLeft(key('note-axt')).dy;
      expect(tester.getTopLeft(key('note-nearby')).dy, greaterThan(axt));
      await tap(tester, key('note-nearby'));
      expect(find.byType(NearbySendScreen), findsOneWidget);

      await tap(tester, key('nearby-scan'));
      expect(announcements.visible, 'The Notes were not sent.');
      expect(find.byType(NearbySendScreen), findsOneWidget);
      final action = announcements.visibleAction;
      announcements.dismiss();
      action?.call();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('The picture holds no code of an app nearby.'),
        findsOneWidget,
      );
    });

    testWidgets('an Area\'s Export ▸ offers it after Export as AXT file…, '
        'and it opens the page on the Area\'s Notes', (tester) async {
      final home = Places(store).addArea('Home');
      Notes(store).capture('Boiler service', place: home.id);
      await start(tester);
      await tap(tester, find.byTooltip('Search and browse'));
      await tap(tester, key('area-menu-${home.id}'));
      await tap(tester, key('area-export-${home.id}'));
      final axt = tester.getTopLeft(key('area-axt-${home.id}')).dy;
      expect(
        tester.getTopLeft(key('area-nearby-${home.id}')).dy,
        greaterThan(axt),
      );
      await tap(tester, key('area-nearby-${home.id}'));
      expect(find.byType(NearbySendScreen), findsOneWidget);
    });

    testWidgets('sent, the top says how many went and came back answered, '
        'and the page closes', (tester) async {
      final note = Notes(store).capture('Pills at 8');
      photos.nextPhoto = onePixelPng;
      pairing.code = 'axt:code';
      final sending = _FakeSending();
      List<String>? ids;
      await start(tester);
      await push(
        tester,
        NearbySendScreen(
          store: store,
          noteIds: [note.id],
          secrets: false,
          start: (_, code, going, {required secrets}) async {
            expect(code, 'axt:code');
            ids = going;
            return sending;
          },
        ),
      );
      // The spinner turns while it sends: pumped, not settled.
      await tester.tap(key('nearby-scan'));
      await tester.pump();
      await tester.pump();
      expect(ids, [note.id]);
      expect(key('nearby-sending'), findsOneWidget);

      sending.result.complete(
        const AxtNearbySent(AxtNearbyEnd.sent, sent: 1, acknowledged: 1),
      );
      await tester.pumpAndSettle();
      expect(announcements.visible, '1 record sent, 1 answered');
      expect(find.byType(NearbySendScreen), findsNothing);
    });

    testWidgets('declined by the other app, the page stays and says why', (
      tester,
    ) async {
      final note = Notes(store).capture('Pills at 8');
      photos.nextPhoto = onePixelPng;
      pairing.code = 'axt:code';
      final sending = _FakeSending();
      await start(tester);
      await push(
        tester,
        NearbySendScreen(
          store: store,
          noteIds: [note.id],
          secrets: false,
          start: (_, _, _, {required secrets}) async => sending,
        ),
      );
      await tester.tap(key('nearby-scan'));
      await tester.pump();
      await tester.pump();
      sending.result.complete(const AxtNearbySent(AxtNearbyEnd.declined));
      await tester.pumpAndSettle();

      expect(announcements.visible, 'The Notes were not sent.');
      expect(find.byType(NearbySendScreen), findsOneWidget);
      expect(key('nearby-sending'), findsNothing);
    });
  });
}

/// Listening for apps nearby without a network: the test adds the
/// events.
final class _FakeTaking implements NearbyTaking {
  @override
  final String code = 'axt:test-code';

  @override
  int taken = 0;

  final controller = StreamController<AxtNearbyEvent>();
  final accepted = <int>[];
  final declined = <int>[];
  var closed = false;

  @override
  Stream<AxtNearbyEvent> get events => controller.stream;

  @override
  Future<void> accept(int connection) async => accepted.add(connection);

  @override
  Future<void> decline(int connection) async => declined.add(connection);

  @override
  Future<void> close() async {
    closed = true;
    await controller.close();
  }
}

/// Sending to an app nearby without a network: the test ends it.
final class _FakeSending implements NearbySending {
  final result = Completer<AxtNearbySent>();

  @override
  Future<AxtNearbySent> get done => result.future;

  @override
  int get sent => 0;

  @override
  Future<void> close() async {}
}
