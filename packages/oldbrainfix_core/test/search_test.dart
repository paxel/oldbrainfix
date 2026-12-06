import 'dart:convert';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

void main() {
  late Store store;
  late Places places;
  late Notes notes;
  late Search search;
  var now = DateTime.utc(2026, 10, 24, 8);

  setUp(() {
    now = DateTime.utc(2026, 10, 24, 8);
    store = Store.inMemory(clock: () => now);
    places = Places(store);
    notes = Notes(store);
    search = Search(store);
  });
  tearDown(() => store.close());

  /// Captures [text] a minute after the last one, filed into [place].
  Note capture(String text, [String? place]) {
    now = now.add(const Duration(minutes: 1));
    return notes.capture(text, place: place);
  }

  test('finds Note text anywhere, ignoring case, newest first', () {
    final home = places.addArea('Household');
    final kitchen = places.addTopic(home.id, 'Kitchen');
    capture('Buy SAUCE', kitchen.id);
    capture('nees mor sauce');
    capture('call the garage', home.id);
    capture('apple sauce recipe', home.id);
    expect(search.notes('sauce').map((n) => n.text), [
      'apple sauce recipe',
      'nees mor sauce',
      'Buy SAUCE',
    ]);
  });

  test('a query matches as typed, spaces included', () {
    capture('mor sauce');
    capture('sauce mor');
    expect(search.notes('  mor sau ').map((n) => n.text), ['mor sauce']);
  });

  test('a blank query finds everything in scope', () {
    capture('a');
    capture('b');
    expect(search.notes('').map((n) => n.text), ['b', 'a']);
    expect(search.notes('   ').length, 2);
  });

  test('inside an Area it searches the Area and its Topics only', () {
    final home = places.addArea('Household');
    final kitchen = places.addTopic(home.id, 'Kitchen');
    final work = places.addArea('Work');
    capture('sauce in the kitchen', kitchen.id);
    capture('sauce at home', home.id);
    capture('sauce at work', work.id);
    capture('unsorted sauce');
    expect(search.notes('sauce', within: home.id).map((n) => n.text), [
      'sauce at home',
      'sauce in the kitchen',
    ]);
  });

  test('inside a Topic it searches that Topic only', () {
    final home = places.addArea('Household');
    final kitchen = places.addTopic(home.id, 'Kitchen');
    final garden = places.addTopic(home.id, 'Garden');
    capture('sauce in the kitchen', kitchen.id);
    capture('sauce in the garden', garden.id);
    capture('sauce at home', home.id);
    expect(search.notes('SAUCE', within: kitchen.id).map((n) => n.text), [
      'sauce in the kitchen',
    ]);
  });

  test('finds a Note by the text of its Amends', () {
    final note = capture('nees mor sauce');
    capture('call the garage');
    now = now.add(const Duration(minutes: 1));
    notes.amend(note.id, 'Update: bought tomatoes');
    expect(search.notes('TOMATO').map((n) => n.id), [note.id]);
  });

  test('finds merged text under the Note it was merged into, once', () {
    final target = capture('shopping');
    final merged = capture('nees mor sauce');
    now = now.add(const Duration(minutes: 1));
    notes.amend(merged.id, 'and basil');
    notes.merge(merged.id, target.id);
    expect(search.notes('sauce').map((n) => n.id), [target.id]);
    expect(search.notes('basil').map((n) => n.id), [target.id]);
  });

  test('follows a Merge chain to the Note at its end', () {
    final first = capture('first');
    final middle = capture('middle');
    final last = capture('last sauce');
    notes.merge(last.id, middle.id);
    notes.merge(middle.id, first.id);
    expect(search.notes('sauce').map((n) => n.id), [first.id]);
  });

  test('Section text of a trashed Note is not found', () {
    final note = capture('shopping');
    now = now.add(const Duration(minutes: 1));
    notes.amend(note.id, 'sauce');
    notes.trash(note.id);
    expect(search.notes('sauce'), isEmpty);
  });

  test('among finds trashed Notes as the search finds Notes, in the order '
      'given', () {
    final text = capture('Old sauce recipe');
    now = now.add(const Duration(minutes: 1));
    final voice = notes.capture(
      '',
      recordings: [Uint8List.fromList(utf8.encode('voice'))],
    );
    // Texts beside the files, as versions before obf-1234 kept them.
    store.append(
      voice.id,
      NoteKeys.transcript(voice.recordings.single),
      'Pick up the parcel',
    );
    now = now.add(const Duration(minutes: 1));
    final photo = notes.capture(
      '',
      photos: [Uint8List.fromList(utf8.encode('photo'))],
    );
    store.append(photo.id, NoteKeys.ocr(photo.photos.single), 'RECEIPT 12,50');
    final amended = capture('Saturday');
    now = now.add(const Duration(minutes: 1));
    notes.amend(amended.id, 'Bring the bags');
    final host = capture('Errands');
    final merged = capture('Opening hours');
    notes.merge(merged.id, host.id);
    final tally = capture('Push-ups');
    final tallies = Tallies(store);
    final reps = tallies.addField(tally.id, name: 'times', unit: 'times');
    tallies.add(tally.id, values: {reps: 20}, line: 'after work');
    final checklist = capture('Trip\nTent\nSleeping bag');
    Checklists(store).make(checklist.id);
    final shopping = capture('Shop\nOat milk');
    ShoppingLists(store).make(shopping.id);
    // Live, so never among the trash's.
    final live = capture('Fresh sauce');
    for (final note in [
      text,
      voice,
      photo,
      amended,
      host,
      tally,
      checklist,
      shopping,
    ]) {
      notes.trash(note.id);
    }
    final trashed = notes.trashed();
    List<String> ids(String query, List<Note> scope) => [
      for (final n in search.among(query, scope)) n.id,
    ];
    expect(ids('SAUCE', trashed), [text.id]);
    expect(ids('parcel', trashed), [voice.id]);
    expect(ids('receipt', trashed), [photo.id]);
    expect(ids('bags', trashed), [amended.id]);
    expect(ids('opening', trashed), [host.id]);
    expect(ids('after work', trashed), [tally.id]);
    expect(ids('sleeping', trashed), [checklist.id]);
    expect(ids('oat', trashed), [shopping.id]);
    expect(search.notes('sauce').length, 1);
    // In the order given, whatever it is; a blank query keeps all.
    final given = trashed.reversed.toList();
    expect(ids('  ', given), [for (final n in given) n.id]);
    expect(ids('sauce', [text, live]), [text.id, live.id]);
    expect(ids('sauce', const []), isEmpty);
  });

  test('Section text counts only inside the searched Area or Topic', () {
    final home = places.addArea('Household');
    final work = places.addArea('Work');
    final atHome = capture('at home', home.id);
    final atWork = capture('at work', work.id);
    now = now.add(const Duration(minutes: 1));
    notes.amend(atHome.id, 'sauce');
    notes.amend(atWork.id, 'sauce');
    expect(search.notes('sauce', within: home.id).map((n) => n.id), [
      atHome.id,
    ]);
  });

  test('a tag, as a tap on it searches, finds every Note holding it in '
      'its text or a Section, in any case, and not the word alone', () {
    final inText = capture('#garten water the beans');
    final inSection = capture('Saturday');
    final longer = capture('#Gartenarbeit: dig');
    capture('Garten without a tag');
    now = now.add(const Duration(minutes: 1));
    notes.amend(inSection.id, 'then the #GARTEN');
    final [tag] = TextTags.find('see #Garten');
    expect(search.notes('#Garten').map((n) => n.id), [
      longer.id,
      inSection.id,
      inText.id,
    ]);
    expect(search.notes(tag.tag).map((n) => n.id), [
      longer.id,
      inSection.id,
      inText.id,
    ]);
    // Lowered letter by letter, as the tag is and the Rust core does.
    final turkish = capture('#İzmir trip');
    final greek = capture('#ΟΔΟΣ');
    expect(search.notes('#izmir').map((n) => n.id), [turkish.id]);
    expect(search.notes('#İZMİR').map((n) => n.id), [turkish.id]);
    expect(search.notes('#οδοσ').map((n) => n.id), [greek.id]);
  });
}
