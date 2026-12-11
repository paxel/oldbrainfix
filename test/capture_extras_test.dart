import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/context_platform.dart';
import 'package:oldbrainfix/src/photo_platform.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'add_a_part.dart';
import 'announced.dart';
import 'editor_actions.dart';
import 'fake_context.dart';
import 'fake_location.dart';
import 'fake_photos.dart';
import 'open_settings.dart';
import 'open_capture.dart';

void main() {
  late Store store;
  late Notes notes;
  late FakeContext source;
  late FakePhotos photos;
  late Announcements announcements;

  setUp(() {
    store = Store.inMemory()..starterSetOffered = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    source = FakeContext();
    photos = FakePhotos();
    announcements = Announcements();
  });
  tearDown(() {
    announcements.dispose();
    store.close();
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        context: source,
        photos: photos,
        announcements: announcements,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> capture(WidgetTester tester, String text) async {
    await openTextCapture(tester);
    await tester.enterText(find.byType(TextField), text);
    await saveCapture(tester);
  }

  Future<void> arrive(
    WidgetTester tester, {
    List<RunningEvent>? events,
    List<String>? devices,
  }) async {
    source.events.complete(events);
    source.devices.complete(devices);
    await tester.pumpAndSettle();
  }

  Future<void> openEditor(WidgetTester tester, String text) async {
    await tap(tester, find.byKey(const ValueKey('browse')));
    await tap(tester, find.byTooltip('All Notes'));
    await tester.longPress(find.text(text));
    await tester.pumpAndSettle();
  }

  // The one line under the text of the detailed card, as the Agenda's
  // just-captured card starts (#170, #189).
  String captured(WidgetTester tester) => tester
      .widget<Text>(
        find
            .descendant(
              of: find.byKey(
                ValueKey('captured-line:${notes.all().single.id}'),
              ),
              matching: find.byType(Text),
            )
            .first,
      )
      .data!;

  group('Capture', () {
    testWidgets('records the running event and the connected device once '
        'they arrive; the line on the card gets them', (tester) async {
      store
        ..calendarContextOn = true
        ..bluetoothContextOn = true;
      await start(tester);
      await capture(tester, 'nees mor sauce');

      expect(find.text('nees mor sauce'), findsOneWidget, reason: 'at once');
      expect(notes.all().single.context.hasMore, isFalse);
      expect(captured(tester), isNot(contains(' · ')));

      await arrive(
        tester,
        events: [
          (title: 'Birthday Anna', allDay: true),
          (title: 'Dentist', allDay: false),
        ],
        devices: ['My Car', 'My Car', ' '],
      );
      final context = notes.all().single.context;
      expect(context.calendarEvents, ['Dentist']);
      expect(context.bluetoothDevices, ['My Car']);
      expect(captured(tester), endsWith(' · Dentist · My Car'));
      expect(source.asked, isEmpty, reason: 'Capture never asks');

      await openEditor(tester, 'nees mor sauce');
      await tester.tap(find.byKey(const ValueKey('badge-captured')));
      await tester.pumpAndSettle();
      expect(find.text('During: Dentist'), findsOneWidget);
      expect(find.text('Connected: My Car'), findsOneWidget);
    });

    testWidgets('the place shows without waiting for the device', (
      tester,
    ) async {
      final home = Coordinates(48.137154, 11.576124);
      NamedPlaces(store).add('Home', home, radius: 100);
      store
        ..locationExplained = true
        ..bluetoothContextOn = true;
      final location = FakeLocation();
      await tester.pumpWidget(
        OldBrainFixApp(store: store, location: location, context: source),
      );
      await tester.pumpAndSettle();
      await capture(tester, 'nees mor sauce');

      location.fix.complete(home);
      await tester.pumpAndSettle();
      expect(find.textContaining(' · Home'), findsOneWidget);
      expect(captured(tester), endsWith(' · Home'));

      source.devices.complete(['My Car']);
      await tester.pumpAndSettle();
      expect(captured(tester), endsWith(' · Home · My Car'));
    });

    testWidgets('looks nothing up while switched off', (tester) async {
      await start(tester);
      await capture(tester, 'nees mor sauce');
      expect(source.eventLookups, 0);
      expect(source.deviceLookups, 0);
      expect(captured(tester), isNot(contains(' · ')));
      expect(notes.all().single.context.hasMore, isFalse);
    });

    testWidgets('a permission taken back is not looked up and never asked', (
      tester,
    ) async {
      store
        ..calendarContextOn = true
        ..bluetoothContextOn = true;
      source.allowed.clear();
      await start(tester);
      await capture(tester, 'nees mor sauce');
      expect(find.byType(AlertDialog), findsNothing);
      expect(source.asked, isEmpty);
      expect(source.eventLookups, 0);
      expect(source.deviceLookups, 0);
    });

    testWidgets('with nothing running and nothing connected nothing more '
        'shows', (tester) async {
      store
        ..calendarContextOn = true
        ..bluetoothContextOn = true;
      await start(tester);
      await capture(tester, 'nees mor sauce');
      await arrive(tester, events: const [], devices: null);
      expect(notes.all().single.context.hasMore, isFalse);
      expect(captured(tester), isNot(contains(' · ')));
    });

    testWidgets('an Amend records its own', (tester) async {
      store.bluetoothContextOn = true;
      source.devices.complete(['Headphones']);
      final note = notes.capture('nees mor sauce');
      await start(tester);
      await openEditor(tester, 'nees mor sauce');
      expect(find.textContaining('Headphones'), findsNothing);

      await addAPart(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'sauce bought',
      );
      await tap(tester, amendAdd);
      // In the Section's one line under its text (#170).
      expect(find.textContaining(' · Headphones'), findsOneWidget);
      expect(notes.sections(note.id).single.context.bluetoothDevices, [
        'Headphones',
      ]);
      expect(notes.byId(note.id)?.context.hasMore, isFalse);
    });
  });

  group('sharing in', () {
    testWidgets('records the app it came from', (tester) async {
      photos.waiting.add(
        const SharedItem(
          text: 'https://example.org/sauce',
          sourceApp: SourceApp('com.whatsapp', label: 'WhatsApp'),
        ),
      );
      await start(tester);
      await saveCapture(tester);

      final note = notes.all().single;
      expect(note.context.sourceApp?.name, 'WhatsApp');
      expect(note.context.sourceApp?.package, 'com.whatsapp');
      expect(captured(tester), endsWith(' · WhatsApp'));

      await openEditor(tester, 'https://example.org/sauce');
      await tester.tap(find.byKey(const ValueKey('badge-captured')));
      await tester.pumpAndSettle();
      expect(find.text('Shared from WhatsApp'), findsOneWidget);
    });

    testWidgets('a share without a source records none', (tester) async {
      photos.waiting.add(const SharedItem(text: 'https://example.org/pills'));
      await start(tester);
      await saveCapture(tester);
      expect(notes.all().single.context.sourceApp, isNull);
      expect(captured(tester), isNot(contains(' · ')));
    });
  });

  group('the switches', () {
    final calendarSwitch = find.byKey(const ValueKey('context-calendar'));
    final bluetoothSwitch = find.byKey(const ValueKey('context-bluetooth'));

    /// The Capture Context page, from Settings: the Bluetooth device.
    Future<void> openPage(WidgetTester tester) async {
      await openSettingsPage(tester, SettingsPage.capture);
      await tester.ensureVisible(find.text('Capture Context'));
      await tap(tester, find.text('Capture Context'));
    }

    /// The Calendar page, from the Agenda's bar: the running appointment.
    Future<void> openCalendar(WidgetTester tester) async {
      await tap(tester, find.byKey(const ValueKey('monthCalendar')));
      await tap(tester, find.byKey(const ValueKey('calendarPage')));
      expect(find.text('Read from your calendar'), findsOneWidget);
    }

    /// Back from the Calendar page and the month calendar to the Agenda.
    Future<void> leaveCalendar(WidgetTester tester) async {
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    bool isOn(WidgetTester tester, Finder finder) =>
        tester.widget<Switch>(finder).value;

    testWidgets('are off until switched on', (tester) async {
      await start(tester);
      await openCalendar(tester);
      expect(isOn(tester, calendarSwitch), isFalse);
      await leaveCalendar(tester);
      await openPage(tester);
      expect(isOn(tester, bluetoothSwitch), isFalse);
      expect(calendarSwitch, findsNothing, reason: 'on the Calendar page');
    });

    testWidgets('switching on explains first, then asks', (tester) async {
      source.allowed.clear();
      await start(tester);
      await openCalendar(tester);
      await tap(tester, calendarSwitch);
      expect(find.text('Remember your appointment?'), findsOneWidget);
      expect(source.asked, isEmpty, reason: 'the explanation comes first');
      await tap(tester, find.text('Allow'));
      expect(source.asked, [ContextKind.calendar]);
      expect(store.calendarContextOn, isTrue);
      expect(isOn(tester, calendarSwitch), isTrue);
      await leaveCalendar(tester);

      await openPage(tester);
      await tap(tester, bluetoothSwitch);
      expect(find.text('Remember what was connected?'), findsOneWidget);
      await tap(tester, find.text('Allow'));
      expect(source.asked, [ContextKind.calendar, ContextKind.bluetooth]);
      expect(store.bluetoothContextOn, isTrue);
    });

    testWidgets('on the iPhone the device explains the audio route, not '
        "Android's Nearby devices (#241)", (tester) async {
      source.allowed.clear();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await start(tester);
        await openPage(tester);
        await tap(tester, bluetoothSwitch);
        expect(find.textContaining('plays sound through'), findsOneWidget);
        expect(find.textContaining('Nearby devices'), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('on Android it names Nearby devices', (tester) async {
      source.allowed.clear();
      await start(tester);
      await openPage(tester);
      await tap(tester, bluetoothSwitch);
      expect(find.textContaining('Nearby devices'), findsOneWidget);
    });

    testWidgets('"Not now" leaves it off and never asks', (tester) async {
      source.allowed.clear();
      await start(tester);
      await openPage(tester);
      await tap(tester, bluetoothSwitch);
      await tap(tester, find.text('Not now'));
      expect(source.asked, isEmpty);
      expect(store.bluetoothContextOn, isFalse);
      expect(isOn(tester, bluetoothSwitch), isFalse);
    });

    testWidgets('a refusal leaves it off and says so at the top', (
      tester,
    ) async {
      source
        ..allowed.clear()
        ..grantOnAsk = false;
      await start(tester);
      await openCalendar(tester);
      await tap(tester, calendarSwitch);
      await tap(tester, find.text('Allow'));
      expect(store.calendarContextOn, isFalse);
      expect(isOn(tester, calendarSwitch), isFalse);
      await expectFailureAnnounced(
        tester,
        announcements,
        'This part of the Capture Context was not switched on.',
        title: 'Not switched on',
        cause: 'Old Brain Fix may not read your calendar.',
        fix:
            'You can allow it in the system settings, then turn this on again.',
      );
    });

    testWidgets('switches off again; a taken-back permission shows off', (
      tester,
    ) async {
      store
        ..calendarContextOn = true
        ..bluetoothContextOn = true;
      source.allowed.remove(ContextKind.bluetooth);
      await start(tester);
      await openCalendar(tester);
      expect(isOn(tester, calendarSwitch), isTrue);
      await tap(tester, calendarSwitch);
      expect(store.calendarContextOn, isFalse);
      expect(isOn(tester, calendarSwitch), isFalse);
      expect(source.asked, isEmpty);
      await leaveCalendar(tester);
      await openPage(tester);
      expect(isOn(tester, bluetoothSwitch), isFalse);
    });

    testWidgets('the Agenda bar keeps its order', (tester) async {
      await start(tester);
      // New Routine and New Session are on All Routines (obf-1185).
      final xs = [
        for (final key in [
          'browse',
          'allRoutines',
          'monthCalendar',
          'quietToday',
          'running',
          'profile',
        ])
          tester.getTopLeft(find.byKey(ValueKey(key))).dx,
      ];
      expect(xs, [...xs]..sort());
      expect(xs.toSet(), hasLength(xs.length));
    });

    testWidgets('are not offered without a source', (tester) async {
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('monthCalendar')));
      expect(find.byKey(const ValueKey('calendarPage')), findsNothing);
      await tap(tester, find.byTooltip('Back'));
      await openSettingsPage(tester, SettingsPage.capture);
      expect(find.text('Capture Context'), findsNothing);
      // Nor the Calendar's row on the page of Agenda and alarms.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, settingsPageRow(SettingsPage.agenda));
      expect(find.byKey(const ValueKey('calendarPage')), findsNothing);
    });
  });

  test('the lookups never ask and skip what is off', () async {
    store.calendarContextOn = true;
    source.events.complete([(title: 'Dentist', allDay: false)]);
    final extras = await currentExtras(store, source);
    expect(extras.calendarEvents, ['Dentist']);
    expect(extras.bluetoothDevices, isEmpty);
    expect(source.deviceLookups, 0);
    expect(source.asked, isEmpty);
  });
}
