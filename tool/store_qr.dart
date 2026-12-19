/// Writes the QR codes of the two store pages for the install page
/// (obf-1333), as SVG files under `site/assets/stores/`:
///
///     dart run tool/store_qr.dart
///
/// `test/store_qr_test.dart` fails while a committed file differs from
/// what this writes, so a changed link cannot leave a stale code behind.
library;

import 'dart:io';

import 'package:qr/qr.dart';

/// The store pages, by the file their QR code goes to.
const storeLinks = {
  'google-play-qr.svg': 'https://play.google.com/store/apps/details?id=io.github.paxel.oldbrainfix',
  'app-store-qr.svg': 'https://apps.apple.com/app/id6830820925',
};

/// Where the files go, from the repository's root.
const storeDir = 'site/assets/stores';

/// The QR code of [link] as an SVG: one dark square per module, with the
/// quiet zone of four modules the standard asks for.
String qrSvg(String link) {
  final image = QrImage(
    QrCode(
      payload: QrPayload.fromString(link),
      errorCorrectLevel: QrErrorCorrectLevel.medium,
    ),
  );
  const quiet = 4;
  final size = image.moduleCount + 2 * quiet;
  final path = StringBuffer();
  for (var r = 0; r < image.moduleCount; r++) {
    for (var c = 0; c < image.moduleCount; c++) {
      if (image.isDark(r, c)) path.write('M${c + quiet} ${r + quiet}h1v1h-1z');
    }
  }
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $size $size" '
      'width="${size * 4}" height="${size * 4}" shape-rendering="crispEdges">'
      '<rect width="$size" height="$size" fill="#fff"/>'
      '<path fill="#000" d="$path"/></svg>\n';
}

void main() {
  Directory(storeDir).createSync(recursive: true);
  for (final MapEntry(key: file, value: link) in storeLinks.entries) {
    File('$storeDir/$file').writeAsStringSync(qrSvg(link));
    stdout.writeln('$storeDir/$file  $link');
  }
}
