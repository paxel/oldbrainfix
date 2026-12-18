import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/store_qr.dart';

// The install page's QR codes (obf-1333) are what tool/store_qr.dart writes
// for the store links, and the page links the same stores.
void main() {
  for (final MapEntry(key: file, value: link) in storeLinks.entries) {
    test('$file holds the QR code of $link', () {
      expect(File('$storeDir/$file').readAsStringSync(), qrSvg(link));
    });
  }

  test('the install page links both stores in both languages', () {
    for (final lang in ['en', 'de']) {
      final page = File('site/$lang/reference/install.html').readAsStringSync();
      for (final MapEntry(key: file, value: link) in storeLinks.entries) {
        expect(page, contains('href="$link"'), reason: '$lang: $link');
        expect(page, contains('stores/$file'), reason: '$lang: $file');
      }
    }
  });
}
