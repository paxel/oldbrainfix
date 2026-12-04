import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'backup_test.dart' show quickKey;

Map<String, Object?> _wire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

/// [contact]'s Device joins [owner]'s Household by invite, as a LAN
/// session makes it: its key is pinned on [owner]'s with its X25519 key
/// and its Profile kept, and [owner]'s Profile kept on it, so each can
/// name the other a Legacy Contact and take a copy of the other's.
void joinByInvite(Store owner, Store contact) {
  final area = owner.share(Places(owner).addArea('Household').id);
  final done = answerSync(
    owner,
    _wire(
      syncRequest(
        contact,
        owner.versionVector(),
        name: 'Pixel',
        hostDevice: owner.deviceId,
        invited: true,
      ),
    ),
    name: 'Desk',
    inviting: Invite(area, role: AreaRole.member),
  )!;
  applyAnswer(contact, _wire(done.answer), shared: true);
  owner.rememberDevice(
    PairedDevice(
      id: contact.deviceId,
      name: 'Pixel',
      fingerprint: '',
      host: null,
      port: null,
      lastSync: contact.clock(),
      shared: true,
    ),
  );
}

/// [owner] sets Backups up, names [contact]'s Device a Legacy Contact,
/// writes one into [ownerDir] with its Legacy copy, and [contact]'s
/// Device takes that copy into [heldDir] (ADR 0066). The copy held, and
/// the contact as [owner] named it, whose Sheet opens it.
Future<({HeldLegacy held, LegacyContact named})> handLegacyOver(
  Store owner,
  Store contact,
  String ownerDir,
  String heldDir,
) async {
  await setUpBackups(owner, 'correct horse', derive: quickKey);
  final named = owner.nameLegacyContact(contact.deviceId);
  final backup = '$ownerDir/one.$backupExtension';
  await writeBackup(owner, backup);
  await makeLegacyCopy(owner, backup, ownerDir);
  final offer = legacyOfferFor(owner, contact.deviceId, ownerDir);
  if (offer == null) throw StateError('no copy for the contact');
  final held = takeLegacyCopy(contact, offer.notice, offer.path, heldDir);
  if (held == null) throw StateError('the contact took no copy');
  return (held: held, named: named);
}
