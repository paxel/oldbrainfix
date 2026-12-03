import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'lan_host.dart';
import 'legacy.dart';
import 'store.dart';

/// Legacy copies over the paired connection of a sync session (ADR
/// 0066), the twin of the desktop core's `legacy_transfer`. After a
/// session the owner's copy, or the notice of a removal, goes to the
/// Legacy Contact's Device, whichever Device hosts:
///
/// - a joining owner's Device posts it to `POST /legacy`, the notice in
///   [legacyHeader], the copy as the body (none for a removal); the
///   contact's host takes the body only once the head showed a copy it
///   wants ([legacyCopyWanted]), and answers 200 when it took it, 409
///   when it does not take it. Either is final: the owner notes it sent;
///   anything else is tried again at the next meeting, a copy at most
///   [legacyTries] times;
/// - a hosting owner's Device names the notice in [legacyHeader] of its
///   answer to `POST /sync`, at every meeting while it is due; the
///   contact's Device takes a removal at once and fetches a copy it wants
///   from `GET /legacy`, at most [legacyTries] times.
///
/// Only on the paired host, for a Device proven by its key; never on the
/// pairing host, whose PIN anyone in the room may hold.

/// Where Legacy copies go over the network.
const legacyPath = '/legacy';

/// The notice of a copy or a removal, its JSON in base64, on a
/// `POST /legacy`, a `GET /legacy` answer and a `/sync` answer.
const legacyHeader = 'x-oldbrainfix-legacy';

/// The largest Legacy copy handed over or taken: a Backup with years of
/// photos and recordings, and still a bound on what a paired Device can
/// put on this one's disk.
const maxLegacyBytes = 4 << 30;

/// How often one copy is handed over or fetched before it waits for the
/// next one: a copy that does not arrive is not sent again at every
/// sync, which comes every minute while the app shows.
const legacyTries = 3;

/// Where a Device keeps its own Legacy copy ([own], `legacy/`) and the
/// copies it holds as someone's Legacy Contact ([held], `legacy-held/`):
/// beside the database, in none of its Backups and never synced.
typedef LegacyDirs = ({String own, String held});

/// The Legacy directories in the app's directory [appDir], made when
/// missing.
LegacyDirs legacyDirsIn(String appDir) {
  final dirs = (own: '$appDir/legacy', held: '$appDir/legacy-held');
  Directory(dirs.own).createSync(recursive: true);
  Directory(dirs.held).createSync(recursive: true);
  return dirs;
}

/// [notice] as [legacyHeader] carries it.
String encodeLegacyNotice(Map<String, Object?> notice) =>
    base64.encode(utf8.encode(jsonEncode(notice)));

/// The notice in [header]; null when it is none.
Map<String, Object?>? decodeLegacyNotice(String? header) {
  if (header == null) return null;
  try {
    final json = jsonDecode(utf8.decode(base64.decode(header.trim())));
    return json is Map<String, Object?> ? json : null;
  } on FormatException {
    return null;
  }
}

// --------------------------------------------------------------- hosting

/// The copy in [dir] for the Device [peer] ([legacyOfferFor]), when it
/// is no larger than [maxLegacyBytes].
LegacyOffer? _offerFor(Store store, String peer, String dir) {
  final offer = legacyOfferFor(store, peer, dir);
  if (offer == null || File(offer.path).lengthSync() > maxLegacyBytes) {
    return null;
  }
  return offer;
}

/// The notice this Device has for [peer]: of its copy or of a removal;
/// null when it has none.
Map<String, Object?>? legacyNoticeFor(
  Store store,
  String peer,
  LegacyDirs dirs,
) => _offerFor(store, peer, dirs.own)?.notice ?? legacyRemovalFor(store, peer);

/// The answer [response] to a `/sync` of [peer], naming the notice this
/// Device has for it in [legacyHeader]. Nothing is noted as sent: the
/// contact's Device fetches a copy it wants and ignores one it holds.
HostResponse legacyAnswer(
  Store store,
  HostResponse response,
  String peer,
  LegacyDirs dirs,
) {
  if (response.status != 200) return response;
  final notice = legacyNoticeFor(store, peer, dirs);
  if (notice == null) return response;
  return response.withHeaders({legacyHeader: encodeLegacyNotice(notice)});
}

/// Where the body of a copy from [device] waits before it is taken:
/// one file per Device and way, in the held copies' directory, so a
/// transfer cut off is overwritten by the next.
String _spoolPath(String dir, String way, String device) {
  final id = sha256.convert(utf8.encode(device)).toString().substring(0, 16);
  return '$dir/$way-$id.part';
}

/// Answers `/legacy` from the paired Device [joiner], proven by its key:
/// `GET` hands out the copy this Device has for it, with its notice;
/// `POST` takes a removal at once, and a copy's head first: the body
/// only for a copy wanted here, signed by [joiner] itself, into the file
/// [HostResponse.goOn] names; then the copy from that file.
HostResponse serveLegacy(
  Store store,
  HostRequest request,
  String joiner,
  LegacyDirs dirs,
) {
  if (request.method == 'GET') {
    final offer = _offerFor(store, joiner, dirs.own);
    if (offer == null) return const HostResponse.status(404);
    return HostResponse.streamed(
      offer.path,
      headers: {legacyHeader: encodeLegacyNotice(offer.notice)},
    );
  }
  if (request.method != 'POST') return const HostResponse.status(404);
  final notice = decodeLegacyNotice(request.header(legacyHeader));
  // Only what the Device that proved itself signed: no Device hands
  // over another's notice.
  if (notice == null || notice['device'] != joiner) {
    return const HostResponse.status(409);
  }
  switch (notice['legacy']) {
    case 'removed':
      final deleted = takeLegacyRemoval(store, notice, dirs.held);
      return HostResponse.status(deleted ? 200 : 409);
    case 'copy':
      final file = request.bodyFile;
      if (file == null) {
        if (!request.awaitsBody ||
            !legacyCopyWanted(store, notice, dirs.held)) {
          return const HostResponse.status(409);
        }
        return HostResponse.goOn(_spoolPath(dirs.held, 'pushed', joiner));
      }
      final held = takeLegacyCopy(store, notice, file, dirs.held);
      return HostResponse.status(held == null ? 409 : 200);
  }
  return const HostResponse.status(409);
}

// --------------------------------------------------------------- joining

/// The tries at handing over or fetching a copy, by way and Device.
const _triesPrefix = 'legacy:tries:';

/// Counts a try at the copy of [hash] with [device] the [way] says;
/// false once it had its [legacyTries].
bool _try(Store store, String way, String device, String hash) {
  final key = '$_triesPrefix$way:$device';
  final tries = switch (store.localSetting(key)?.split(' ')) {
    [final seen, final count] when seen == hash =>
      int.tryParse(count) ?? legacyTries,
    _ => 0,
  };
  if (tries >= legacyTries) return false;
  store.setLocalSetting(key, '$hash ${tries + 1}');
  return true;
}

/// The Legacy step after a session with the paired Device [peer] hosting
/// at [base]: this Device's copy or removal goes to it ([legacyOfferFor],
/// [legacyRemovalFor]), and the notice [named] its `/sync` answer named
/// is taken: a removal at once, a copy wanted here fetched. Each request
/// goes with the headers [auth] makes, a fresh nonce's. Throws what the
/// network throws; the session stands all the same.
Future<void> legacyAfterSync(
  Store store,
  LegacyDirs dirs, {
  required HttpClient client,
  required Uri base,
  required String peer,
  required String? named,
  required Future<Map<String, String>> Function() auth,
}) async {
  final url = base.replace(path: legacyPath);
  if (legacyRemovalFor(store, peer) case final removal?) {
    final status = await _post(client, url, await auth(), removal, null);
    if (status == 200 || status == 409) legacyRemovalSent(store, peer);
  }
  if (_offerFor(store, peer, dirs.own) case final offer?) {
    final hash = offer.notice['hash'] as String;
    if (_try(store, 'push', peer, hash)) {
      final status = await _post(
        client,
        url,
        await auth(),
        offer.notice,
        offer.path,
      );
      if (status == 200 || status == 409) legacyOfferSent(store, peer, hash);
    }
  }
  final notice = decodeLegacyNotice(named);
  if (notice == null || notice['device'] != peer) return;
  switch (notice['legacy']) {
    case 'removed':
      takeLegacyRemoval(store, notice, dirs.held);
    case 'copy':
      final hash = notice['hash'];
      if (hash is! String ||
          !legacyCopyWanted(store, notice, dirs.held) ||
          !_try(store, 'fetch', peer, hash)) {
        return;
      }
      await _fetch(store, client, url, await auth(), peer, dirs.held);
  }
}

/// Posts [notice], with the file at [path] as the body when given, to
/// [url]; the status that came back. A copy may take long: the time
/// allowed grows with its size, a quarter of a megabyte a second at
/// least.
Future<int> _post(
  HttpClient client,
  Uri url,
  Map<String, String> auth,
  Map<String, Object?> notice,
  String? path,
) async {
  final length = path == null ? 0 : File(path).lengthSync();
  Future<int> send() async {
    final req = await client.postUrl(url);
    auth.forEach(req.headers.set);
    req.headers.set(legacyHeader, encodeLegacyNotice(notice));
    req.contentLength = length;
    if (path != null) {
      req.headers.contentType = ContentType.binary;
      await req.addStream(File(path).openRead(0, length));
    }
    final res = await req.close();
    await res.drain<void>();
    return res.statusCode;
  }

  return send().timeout(Duration(seconds: 60 + length ~/ (256 << 10)));
}

/// Fetches the copy the Device [peer] has for this one from [url] into
/// the held copies' directory [dir] and takes it with the notice that
/// came along ([takeLegacyCopy]); what came is deleted after.
Future<void> _fetch(
  Store store,
  HttpClient client,
  Uri url,
  Map<String, String> auth,
  String peer,
  String dir,
) async {
  final req = await client.getUrl(url);
  auth.forEach(req.headers.set);
  final res = await req.close();
  final length = res.contentLength;
  final notice = decodeLegacyNotice(res.headers.value(legacyHeader));
  if (res.statusCode != 200 ||
      length < 0 ||
      length > maxLegacyBytes ||
      notice == null ||
      notice['device'] != peer) {
    await res.drain<void>();
    return;
  }
  final spool = File(_spoolPath(dir, 'fetched', peer));
  try {
    final sink = spool.openWrite();
    var written = 0;
    try {
      // A host that stops sending is given up on.
      await for (final chunk in res.timeout(const Duration(seconds: 60))) {
        written += chunk.length;
        if (written > length) break;
        sink.add(chunk);
      }
    } finally {
      await sink.close();
    }
    if (written == length) takeLegacyCopy(store, notice, spool.path, dir);
  } finally {
    if (spool.existsSync()) spool.deleteSync();
  }
}
