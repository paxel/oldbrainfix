import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/auto_sync.dart';
import 'package:oldbrainfix/src/running.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// Who each sync row of the page Running names (obf-1324).
void main() {
  final t = lookupAppLocalizations(const Locale('en'));
  late Store ann;
  late Store ben;

  setUp(() {
    ann = Store.inMemory()
      ..applyProfileDefaults(name: 'Ann')
      ..renameOwnProfile('Ann');
    ben = Store.inMemory()
      ..applyProfileDefaults(name: 'Ben')
      ..renameOwnProfile('Ben');
    ben.openProfileCard(ann.profileCard()!);
    ann.openProfileCard(ben.profileCard(back: true)!);
  });

  tearDown(() {
    ann.close();
    ben.close();
  });

  test('a paired Device by its name', () {
    ann.rememberDevice(
      PairedDevice(
        id: 'desk',
        name: 'Desk',
        fingerprint: 'ab' * 32,
        host: '192.168.1.5',
        port: 4000,
        lastSync: DateTime.utc(2026, 10, 24, 6),
      ),
    );
    expect(syncCounterpart(t, ann, 'desk'), 'Desk');
  });

  test('the shared folder by its own name without a Shared Area', () {
    expect(syncCounterpart(t, ann, AutoSync.folderId), 'Shared folder');
  });

  test('the shared folder by the Shared Area and the people it travels '
      'with by the folder', () {
    final house = Places(ann).addArea('Family');
    shareAreaWith(
      ann,
      house.id,
      ben.ownProfile!.id,
      role: AreaRole.member,
      transport: Transport.folder,
    );
    expect(syncCounterpart(t, ann, AutoSync.folderId), 'Family: Ben');
  });

  test('a Shared Area that travels by bundles is not named', () {
    final house = Places(ann).addArea('Family');
    shareAreaWith(
      ann,
      house.id,
      ben.ownProfile!.id,
      role: AreaRole.member,
      transport: Transport.bundle,
    );
    expect(syncCounterpart(t, ann, AutoSync.folderId), 'Shared folder');
  });
}
