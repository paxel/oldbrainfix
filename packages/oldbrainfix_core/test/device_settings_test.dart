import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

void main() {
  test('the theme follows the system until the Device overrides it', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.themeChoice, ThemeChoice.system);
  });

  test('a theme override is kept per Device and survives', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    store.themeChoice = ThemeChoice.dark;
    expect(store.themeChoice, ThemeChoice.dark);
    expect(store.localSetting('theme'), 'dark');
    store.themeChoice = ThemeChoice.light;
    expect(store.themeChoice, ThemeChoice.light);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('an unknown stored theme reads as following the system', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    store.setLocalSetting('theme', 'purple');
    expect(store.themeChoice, ThemeChoice.system);
  });

  test('all-day items remind from 15:00 until this Device sets a time', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.allDayFrom, ClockTime(15, 0));
    store.allDayFrom = ClockTime(11, 30);
    expect(store.allDayFrom, ClockTime(11, 30));
    expect(store.localSetting('allDayFrom'), '11:30');
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
    store.setLocalSetting('allDayFrom', 'noon');
    expect(store.allDayFrom, ClockTime(15, 0), reason: 'unreadable: default');
  });

  test('the day starts when the Quiet Hours end, at 09:00 without them', () {
    final store = Store.inMemory(
      clock: () => DateTime.utc(2026, 11, 3, 13, 20, 59),
    );
    addTearDown(store.close);
    expect(store.dayStart, ClockTime(8, 0), reason: 'default 22:00-08:00');
    store.quietHours = QuietHours(ClockTime(23, 30), ClockTime(6, 45));
    expect(store.dayStart, ClockTime(6, 45));
    // Now on the wall clock, an hour ahead of UTC here, to the minute.
    expect(
      store.sentenceNow((utc) => utc.add(const Duration(hours: 1))),
      SentenceNow(Day(2026, 11, 3), ClockTime(14, 20), ClockTime(6, 45)),
    );
    store.quietHours = QuietHours(ClockTime(7, 0), ClockTime(7, 0));
    expect(store.dayStart, ClockTime(9, 0), reason: 'empty');
    store.quietHours = QuietHours(ClockTime(23, 30), ClockTime(6, 45));
    store.quietHoursOn = false;
    expect(store.dayStart, ClockTime(9, 0), reason: 'switched off');
  });

  test('the Starter Set is offered until this Device has offered it', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.starterSetOffered, isFalse);
    store.starterSetOffered = true;
    expect(store.starterSetOffered, isTrue);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('the location is explained until this Device has explained it', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.locationExplained, isFalse);
    store.locationExplained = true;
    expect(store.locationExplained, isTrue);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('calendar and Bluetooth context are off until switched on', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.calendarContextOn, isFalse);
    expect(store.bluetoothContextOn, isFalse);
    store
      ..calendarContextOn = true
      ..bluetoothContextOn = true;
    expect(store.calendarContextOn, isTrue);
    expect(store.bluetoothContextOn, isTrue);
    store.calendarContextOn = false;
    expect(store.calendarContextOn, isFalse);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('the Agenda shows no calendar until switched on and picked', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.agendaCalendarOn, isFalse);
    expect(store.agendaCalendars, isEmpty);
    store
      ..agendaCalendarOn = true
      ..agendaCalendars = {'7', '3'};
    expect(store.agendaCalendarOn, isTrue);
    expect(store.agendaCalendars, {'3', '7'});
    store.agendaCalendarOn = false;
    expect(store.agendaCalendars, {'3', '7'}, reason: 'kept while off');
    store.setLocalSetting('agendaCalendars', 'not json');
    expect(store.agendaCalendars, isEmpty);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('File into… keeps the last three places filed into, latest first', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.recentlyFiledInto, isEmpty);
    store
      ..filedInto('a')
      ..filedInto('b')
      ..filedInto('c');
    expect(store.recentlyFiledInto, ['c', 'b', 'a']);
    store.filedInto('a');
    expect(store.recentlyFiledInto, ['a', 'c', 'b'], reason: 'once, moved up');
    store.filedInto('d');
    expect(store.recentlyFiledInto, ['d', 'a', 'c'], reason: 'b forgotten');
    expect(store.localSetting('recentlyFiledInto'), '["d","a","c"]');
    store.setLocalSetting('recentlyFiledInto', '["x",7,"x","y","z","w"]');
    expect(store.recentlyFiledInto, ['x', 'y', 'z']);
    store.setLocalSetting('recentlyFiledInto', 'not json');
    expect(store.recentlyFiledInto, isEmpty);
    store.filedInto('e');
    expect(store.recentlyFiledInto, ['e']);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('Add to Note… keeps the last three Notes added to, latest first', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.recentlyAddedTo, isEmpty);
    store
      ..addedTo('a')
      ..addedTo('b')
      ..addedTo('c');
    expect(store.recentlyAddedTo, ['c', 'b', 'a']);
    store.addedTo('a');
    expect(store.recentlyAddedTo, ['a', 'c', 'b'], reason: 'once, moved up');
    store.addedTo('d');
    expect(store.recentlyAddedTo, ['d', 'a', 'c'], reason: 'b forgotten');
    expect(store.localSetting('recentlyAddedTo'), '["d","a","c"]');
    expect(store.recentlyFiledInto, isEmpty, reason: 'a list of its own');
    store.setLocalSetting('recentlyAddedTo', '["x",7,"x","y","z","w"]');
    expect(store.recentlyAddedTo, ['x', 'y', 'z']);
    store.setLocalSetting('recentlyAddedTo', 'not json');
    expect(store.recentlyAddedTo, isEmpty);
    store.addedTo('e');
    expect(store.recentlyAddedTo, ['e']);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('the alarm setup is offered until this Device has walked it', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.alarmSetupDone, isFalse);
    store.alarmSetupDone = true;
    expect(store.alarmSetupDone, isTrue);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test("Occurrences ring with the app's own sound until one is chosen", () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.alarmSound, isNull);
    const chosen = 'content://media/internal/audio/media/42';
    store.alarmSound = chosen;
    expect(store.alarmSound, chosen);
    expect(store.localSetting('alarmSound'), chosen);
    store.alarmSound = '  ';
    expect(store.alarmSound, isNull);
    expect(store.localSetting('alarmSound'), isNull);
    store.alarmSound = chosen;
    store.alarmSound = null;
    expect(store.alarmSound, isNull);
    store.setLocalSetting('alarmSound', '');
    expect(store.alarmSound, isNull);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('Re-nag every 10 min until this Device sets its own interval', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.renagInterval, const Duration(minutes: 10));
    store.renagInterval = const Duration(minutes: 30);
    expect(store.renagInterval, const Duration(minutes: 30));
    expect(() => store.renagInterval = Duration.zero, throwsArgumentError);
    store.setLocalSetting('renagMinutes', 'often');
    expect(store.renagInterval, const Duration(minutes: 10));
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('"seen" is kept per Device', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.missedSeen, isNull);
    final seen = DateTime.utc(2026, 10, 24, 7);
    store.missedSeen = seen;
    expect(store.missedSeen, seen);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('Streaks show until this Device switches them off', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.streaksOn, isTrue);
    store.streaksOn = false;
    expect(store.streaksOn, isFalse);
    store.streaksOn = true;
    expect(store.streaksOn, isTrue);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('notifications show until this Device switches them off, under the '
      'desktop\'s key (obf-1261)', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.alertsOn, isTrue);
    store.alertsOn = false;
    expect(store.alertsOn, isFalse);
    expect(store.localSetting('alertsOff'), 'true');
    store.alertsOn = true;
    expect(store.alertsOn, isTrue);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('the Agenda strikes through what is checked until this Device hides '
      'it (#217)', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.agendaHidesChecked, isFalse);
    store.agendaHidesChecked = true;
    expect(store.agendaHidesChecked, isTrue);
    expect(store.localSetting('agendaHideChecked'), 'true');
    store.agendaHidesChecked = false;
    expect(store.agendaHidesChecked, isFalse);
    store.setLocalSetting('agendaHideChecked', 'garbled');
    expect(store.agendaHidesChecked, isFalse);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('text, icons and tap targets stay their size until this Device '
      'switches on Fat fingers (#224)', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.fatFingers, isFalse);
    store.fatFingers = true;
    expect(store.fatFingers, isTrue);
    expect(store.localSetting('fatFingers'), 'true');
    store.fatFingers = false;
    expect(store.fatFingers, isFalse);
    store.setLocalSetting('fatFingers', 'garbled');
    expect(store.fatFingers, isFalse);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('actions show as words until this Device switches on Pictograms '
      '(obf-1422)', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.pictograms, isFalse);
    store.pictograms = true;
    expect(store.pictograms, isTrue);
    expect(store.localSetting('pictograms'), 'true');
    store.pictograms = false;
    expect(store.pictograms, isFalse);
    store.setLocalSetting('pictograms', 'garbled');
    expect(store.pictograms, isFalse);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('Snooze waits normal until this Device picks a longer level '
      '(obf-1339)', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.snoozeLevel, SnoozeLevel.normal);
    for (final level in SnoozeLevel.values) {
      store.snoozeLevel = level;
      expect(store.snoozeLevel, level);
      expect(store.localSetting('snoozeLevel'), level.name);
    }
    expect(
      [for (final l in SnoozeLevel.values) l.minutes],
      [
        [10, 30, 60],
        [60, 120, 180],
        [120, 240, 480],
      ],
    );
    store.setLocalSetting('snoozeLevel', 'garbled');
    expect(store.snoozeLevel, SnoozeLevel.normal);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('the text shows normal until this Device picks a larger step, '
      'apart from Fat fingers (#326, obf-1019)', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.textSize, TextSize.normal);
    for (final size in TextSize.values) {
      store.textSize = size;
      expect(store.textSize, size);
      expect(store.localSetting('textSize'), size.name);
    }
    expect(store.fatFingers, isFalse, reason: 'a setting of its own');
    expect([for (final s in TextSize.values) s.factor], [1.0, 1.15, 1.3]);
    store.setLocalSetting('textSize', 'garbled');
    expect(store.textSize, TextSize.normal);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('the Agenda showed a row per Shopping List with Lines back unless '
      'this Device chose another way', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.shoppingAgenda, ShoppingAgenda.back);
    // As a version before #186 wrote it.
    for (final way in ShoppingAgenda.values) {
      store.setLocalSetting('shoppingAgenda', way.name);
      expect(store.shoppingAgenda, way);
    }
    store.setLocalSetting('shoppingAgenda', 'sideways');
    expect(store.shoppingAgenda, ShoppingAgenda.back);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('Ask is off until this Device switches it on, and is never '
      'synced', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.askOn, isFalse);
    store.askOn = true;
    expect(store.askOn, isTrue);
    expect(store.localSetting('askOn'), 'true');
    store.askOn = false;
    expect(store.askOn, isFalse);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('the two-row editor is on until this Device switches it off', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.twoRowEditorOn, isTrue);
    store.twoRowEditorOn = false;
    expect(store.twoRowEditorOn, isFalse);
    expect(store.localSetting('twoRowEditorOff'), 'true');
    store.twoRowEditorOn = true;
    expect(store.twoRowEditorOn, isTrue);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('the quick note shows its extras once this Device switches each '
      'on, and its Nudge buttons until it switches them off', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    for (final control in QuickNoteControl.values) {
      expect(store.quickNoteShows(control), isFalse, reason: control.name);
    }
    expect(store.quickNoteNudgeButtonsOn, isTrue);
    store.setQuickNoteShows(QuickNoteControl.fileInto, true);
    store.setQuickNoteShows(QuickNoteControl.formatBar, true);
    expect(store.quickNoteShows(QuickNoteControl.fileInto), isTrue);
    expect(store.quickNoteShows(QuickNoteControl.formatBar), isTrue);
    expect(store.quickNoteShows(QuickNoteControl.schedule), isFalse);
    expect(store.localSetting('quickNoteFileInto'), 'true');
    expect(store.localSetting('quickNoteFormatBar'), 'true');
    store.setQuickNoteShows(QuickNoteControl.fileInto, false);
    expect(store.quickNoteShows(QuickNoteControl.fileInto), isFalse);
    store.quickNoteNudgeButtonsOn = false;
    expect(store.quickNoteNudgeButtonsOn, isFalse);
    expect(store.localSetting('quickNoteNudgeButtonsOff'), 'true');
    store.quickNoteNudgeButtonsOn = true;
    expect(store.quickNoteNudgeButtonsOn, isTrue);
    expect(
      [for (final control in QuickNoteControl.values) control.key],
      [
        'quickNoteFileInto',
        'quickNoteSchedule',
        'quickNoteShopping',
        'quickNoteImportance',
        'quickNoteFormatBar',
      ],
    );
    // The Shopping List a capture went into last (#276).
    expect(store.lastShoppingList, isNull);
    store.lastShoppingList = 'note:weekly';
    expect(store.lastShoppingList, 'note:weekly');
    expect(store.localSetting('lastShoppingList'), 'note:weekly');
    store.lastShoppingList = null;
    expect(store.lastShoppingList, isNull);
    store.setLocalSetting('lastShoppingList', '');
    expect(store.lastShoppingList, isNull);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('recordings play at normal speed until this Device chooses one', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    expect(store.playbackSpeed, 1);
    expect(store.chosenPlaybackSpeed, isNull);
    store.playbackSpeed = 0.75;
    expect(store.playbackSpeed, 0.75);
    expect(store.localSetting('playbackSpeed'), '0.75');
    store.playbackSpeed = 2;
    expect(store.localSetting('playbackSpeed'), '2.0');
    expect(() => store.playbackSpeed = 1.25, throwsArgumentError);
    expect(store.playbackSpeed, 2);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });

  test('the playback speed the phone kept before carries over as it is', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    // As the phone's app wrote it in 0.1.1.
    store.setLocalSetting('playbackSpeed', '1.5');
    expect(store.playbackSpeed, 1.5);
    expect(store.chosenPlaybackSpeed, 1.5);
    for (final kept in ['7', 'fast', '1.25', '']) {
      store.setLocalSetting('playbackSpeed', kept);
      expect(store.playbackSpeed, 1, reason: kept);
      expect(store.chosenPlaybackSpeed, isNull, reason: kept);
    }
  });

  test('asking its own provider is allowed per provider, host and '
      'model, whatever its key (#267, obf-1192)', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    final claude = AskProvider.entered(AskProtocol.anthropic, key: 'sk-a');
    final other = AskProvider.entered(
      AskProtocol.openai,
      url: 'https://api.deepseek.com/v1',
      model: 'deepseek-chat',
    );
    final otherModel = AskProvider.entered(
      AskProtocol.anthropic,
      model: 'claude-haiku',
      key: 'sk-a',
    );
    final otherHost = AskProvider.entered(
      AskProtocol.openai,
      url: 'https://openrouter.ai/api/v1',
      model: 'deepseek-chat',
    );
    expect(store.askAllowed(claude), isFalse);
    store.allowAsking(claude);
    expect(store.askAllowed(claude), isTrue);
    expect(store.askAllowed(other), isFalse, reason: 'another provider');
    expect(store.askAllowed(otherModel), isFalse, reason: 'another model');
    expect(
      store.askAllowed(AskProvider.entered(AskProtocol.anthropic, key: 'b')),
      isTrue,
      reason: 'another key',
    );
    store
      ..allowAsking(other)
      ..allowAsking(claude);
    expect(store.askAllowed(claude), isTrue, reason: 'both kept');
    expect(store.askAllowed(other), isTrue);
    expect(store.askAllowed(otherHost), isFalse, reason: 'another host');
    expect(
      store.localSetting('askAllowed'),
      jsonEncode([
        jsonEncode(['anthropic', 'api.anthropic.com', 'claude-opus-5-5']),
        jsonEncode(['openai', 'api.deepseek.com', 'deepseek-chat']),
      ]),
      reason: 'once each',
    );
    store.setLocalSetting('askAllowed', 'not json');
    expect(store.askAllowed(claude), isFalse);
    expect(store.allEntries(), isEmpty, reason: 'settings are never logged');
  });
}
