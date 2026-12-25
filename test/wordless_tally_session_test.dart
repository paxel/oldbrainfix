import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// A blank Tally goes by "Tally" and a blank Session by "Session" where
/// only their words fit, in their rows, the Agenda, the widgets and the
/// pickers, as their kinds are named, not "Photo" (obf-1389); one with a
/// photo still by its photo.
void main() {
  late Store store;
  late Notes notes;

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 24, 8));
    notes = Notes(store);
  });
  tearDown(() => store.close());

  final daily = Schedule(
    start: Day(2026, 12, 25),
    times: [ClockTime(10, 0)],
    rule: Recurrence(frequency: Frequency.daily),
  );

  test('a blank Tally and a blank Session are titled by their kinds, in '
      'English and German', () {
    final pushUps = notes.capture('').id;
    Tallies(store).addField(pushUps, name: 'Times');
    final sport = notes.capture('').id;
    Sessions(
      store,
    ).spawn(sport, daily, pool: [pushUps], count: 1, rule: SessionRule.rolling);
    final en = lookupAppLocalizations(const Locale('en'));
    final de = lookupAppLocalizations(const Locale('de'));
    final tally = notes.byId(pushUps);
    expect(tally?.wordless, Wordless.tally);
    expect(tally == null ? null : noteText(en, tally), en.tallyHeading);
    expect(tally == null ? null : noteText(de, tally), de.tallyHeading);
    expect(tally == null ? null : noteCalendarText(en, tally), en.tallyHeading);
    final session = notes.byId(sport);
    expect(session?.wordless, Wordless.session);
    expect(session == null ? null : noteText(en, session), en.session);
    expect(session == null ? null : noteText(de, session), de.session);
    expect(session == null ? null : noteCalendarText(en, session), en.session);
  });

  test('a Tally with words or a photo goes by them', () {
    final named = notes.capture('Push-ups').id;
    Tallies(store).addField(named, name: 'Times');
    final en = lookupAppLocalizations(const Locale('en'));
    final note = notes.byId(named);
    expect(note == null ? null : noteText(en, note), 'Push-ups');
    final chart = notes
        .capture(
          '',
          photos: [
            Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9, 1]),
          ],
        )
        .id;
    Tallies(store).addField(chart, name: 'Times');
    final withPhoto = notes.byId(chart);
    expect(withPhoto?.wordless, Wordless.photo);
    expect(withPhoto == null ? null : noteText(en, withPhoto), en.photo);
  });
}
