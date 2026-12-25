import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// A blank Account goes by "Account" where only its words fit, in its
/// rows, the Agenda, the widgets and the pickers, as its card names it,
/// not "Photo" (obf-1384); one with a photo still by its photo.
void main() {
  late Store store;
  late Notes notes;

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 23, 8));
    notes = Notes(store);
  });
  tearDown(() => store.close());

  test('a blank Account is titled Account, in English and German', () {
    final giro = notes.capture('').id;
    AccountNotes(store).make(giro, 'EUR');
    final note = notes.byId(giro);
    expect(note?.wordless, Wordless.account);
    final en = lookupAppLocalizations(const Locale('en'));
    final de = lookupAppLocalizations(const Locale('de'));
    expect(note == null ? null : noteText(en, note), en.kindAccount);
    expect(note == null ? null : noteText(de, note), de.kindAccount);
    expect(note == null ? null : noteCalendarText(en, note), en.kindAccount);
  });

  test('an Account with words or a photo goes by them', () {
    final named = notes.capture('Giro').id;
    AccountNotes(store).make(named, 'EUR');
    final en = lookupAppLocalizations(const Locale('en'));
    final note = notes.byId(named);
    expect(note == null ? null : noteText(en, note), 'Giro');
    final receipt = notes
        .capture(
          '',
          photos: [
            Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9, 1]),
          ],
        )
        .id;
    AccountNotes(store).make(receipt, 'EUR');
    final withPhoto = notes.byId(receipt);
    expect(withPhoto?.wordless, Wordless.photo);
    expect(withPhoto == null ? null : noteText(en, withPhoto), en.photo);
  });
}
