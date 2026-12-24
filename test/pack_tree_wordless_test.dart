import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/pack_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// A Note without words goes by its kind in a Pack's tree, as the lists
/// name it: a blank Login, Account, Person, Checklist and Shopping List
/// each by the kind's name, never by an empty label (obf-1393).
void main() {
  late Store store;
  late Notes notes;
  late Area home;
  late Map<NoteKind, String> ids;

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 24, 8));
    notes = Notes(store);
    home = Places(store).addArea('Home');
    String blank() => notes.capture('', place: home.id).id;
    final login = blank();
    Logins(store).make(login);
    final account = blank();
    AccountNotes(store).make(account, 'EUR');
    final person = blank();
    PersonNotes(store).make(person);
    final checklist = blank();
    Checklists(store).make(checklist);
    final shopping = blank();
    ShoppingLists(store).make(shopping);
    ids = {
      NoteKind.login: login,
      NoteKind.account: account,
      NoteKind.person: person,
      NoteKind.checklist: checklist,
      NoteKind.shoppingList: shopping,
    };
  });
  tearDown(() => store.close());

  final en = lookupAppLocalizations(const Locale('en'));
  final names = {
    NoteKind.login: en.kindLogin,
    NoteKind.account: en.kindAccount,
    NoteKind.person: en.kindPerson,
    NoteKind.checklist: en.checklistHeading,
    NoteKind.shoppingList: en.shoppingHeading,
  };

  Future<void> show(WidgetTester tester, Pack pack) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: PackTreeView(
              pack: pack,
              ticks: pack.allKeys(),
              onTick: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The label of each Note's row in [pack]'s tree, by the Note's kind as
  /// the Pack carries it.
  Map<NoteKind, String?> labels(WidgetTester tester, Pack pack) {
    final out = <NoteKind, String?>{};
    void walk(PackItem item) {
      if (item.kind == PackItemKind.note) {
        final at = item.note;
        if (at != null) {
          final row = tester.widget<CheckboxListTile>(
            find.byKey(ValueKey('pack-item-${item.key}')),
          );
          final title = row.title;
          out[pack.notes[at].kind] = title is Text ? title.data : null;
        }
      }
      item.children.forEach(walk);
    }

    pack.tree().forEach(walk);
    return out;
  }

  /// What the lists call the Note of [kind].
  String listed(NoteKind kind) => switch (notes.byId(ids[kind] ?? '')) {
    final note? => noteText(en, note),
    null => '',
  };

  testWidgets('the export tree and a Pack taken in name each blank Note by '
      'its kind', (tester) async {
    final pack = store.packOf(home.id);
    final taken = readPack(checkPack(store.writePack(pack, pack.allKeys())));
    // A Pack's file carries a Person as a Plain Note: its kind is not
    // known on these two trees.
    const kinds = [
      NoteKind.login,
      NoteKind.account,
      NoteKind.checklist,
      NoteKind.shoppingList,
    ];
    for (final shown in [pack, taken]) {
      await show(tester, shown);
      final got = labels(tester, shown);
      for (final kind in kinds) {
        expect(got[kind], names[kind], reason: '$kind');
        expect(got[kind], listed(kind), reason: '$kind as listed');
      }
      // The blank Person, carried plain: never an empty label.
      expect(got[NoteKind.plain], en.kindPlain);
    }
  });

  testWidgets('the tree of Notes taken back names a blank Person, too', (
    tester,
  ) async {
    // As a Backup's Notes taken back and a Legacy space's Area taken
    // over carry them: every kind whole.
    final pack = store.packOfArea(home.id);
    await show(tester, pack);
    final got = labels(tester, pack);
    for (final kind in names.keys) {
      expect(got[kind], names[kind], reason: '$kind');
      expect(got[kind], listed(kind), reason: '$kind as listed');
    }
  });
}
