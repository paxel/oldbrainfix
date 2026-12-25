import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/agenda_reader.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// A Plain Note that holds nothing goes by "Plain Note" where only its
/// words fit, in its rows, the Agenda, the widgets, the pickers and its
/// alarms, as its kind is named, not "Photo" (obf-1395); one with a
/// photo still by its photo.
void main() {
  late Store store;
  late Notes notes;

  setUpAll(initializeDateFormatting);
  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 24, 8));
    notes = Notes(store);
  });
  tearDown(() => store.close());

  final en = lookupAppLocalizations(const Locale('en'));
  final de = lookupAppLocalizations(const Locale('de'));

  test('a Note that holds nothing is titled Plain Note, in English and '
      'German', () {
    final note = notes.byId(notes.capture('').id);
    expect(note?.wordless, Wordless.plain);
    expect(note == null ? null : noteText(en, note), en.kindPlain);
    expect(note == null ? null : noteText(de, note), de.kindPlain);
    expect(note == null ? null : noteCalendarText(en, note), en.kindPlain);
    expect(en.kindPlain, 'Plain Note');
  });

  test('a Note with only a photo is still titled Photo', () {
    final receipt = notes.capture(
      '',
      photos: [
        Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9, 1]),
      ],
    );
    final note = notes.byId(receipt.id);
    expect(note?.wordless, Wordless.photo);
    expect(note == null ? null : noteText(en, note), en.photo);
  });

  test('the alarm of a Note that holds nothing reads Plain Note', () {
    final empty = notes.capture('').id;
    Routines(store).spawn(
      empty,
      Schedule(start: Day(2026, 12, 24), times: [ClockTime(18, 0)]),
    );
    final plan = planAlarms(store, (utc) => utc, en, 'en');
    expect(plan.armed, isNotEmpty);
    expect({for (final armed in plan.armed) armed.title}, {'Plain Note'});
  });
}
