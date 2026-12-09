import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:oldbrainfix/src/photo_platform.dart';

/// A valid 1×1 PNG: photo bytes widget tests can decode.
final Uint8List onePixelPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0xF0,
  0x1F,
  0x00,
  0x05,
  0x00,
  0x01,
  0xFF,
  0x89,
  0x99,
  0x3D,
  0x1D,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

/// Another valid photo, different bytes: [onePixelPng] with a trailing
/// byte after its end.
final Uint8List otherPng = Uint8List.fromList([...onePixelPng, 0]);

/// A [PhotoPlatform] the test drives: what the camera hands back, what
/// the clipboard holds, what other apps share in, and what becomes of a
/// photo saved or copied out of its Note.
class FakePhotos implements PhotoPlatform {
  /// What the next photo taken is; null as if the user backed out.
  Uint8List? nextPhoto;

  /// When set, taking a photo waits for it, as while the camera app is
  /// open; it overrides [nextPhoto].
  Completer<Uint8List?>? camera;

  /// How often the camera was opened.
  int taken = 0;

  /// What the picker hands back next; empty as if the user closed it.
  List<Uint8List> nextPicked;

  /// When set, picking waits for it, as while the pictures are read; it
  /// overrides [nextPicked].
  Completer<List<Uint8List>>? picker;

  /// How often the picker was opened.
  int picks = 0;

  /// What the clipboard holds for the next Paste; null as if it held
  /// nothing usable.
  SharedItem? clipboard;

  /// How often the clipboard was read.
  int pastes = 0;

  /// The shares not taken yet, oldest first.
  final waiting = <SharedItem>[];

  final _arrived = StreamController<void>.broadcast();

  /// What saving a photo into the Device's Pictures answers.
  PhotoSaved saves = PhotoSaved.saved;

  /// The photos saved, by the name each went as, with their bytes as
  /// they were when saved; also those that failed.
  final saved = <String, List<int>>{};

  /// Whether the clipboard takes a picture.
  bool copies = true;

  /// The photo files put on the clipboard, with their types.
  final copied = <({String path, String type})>[];

  /// Whether the clipboard takes HTML beside the text.
  bool copiesHtml = true;

  /// The texts put on the clipboard with HTML beside them, also those it
  /// did not take.
  final copiedHtml = <({String text, String html})>[];

  /// The HTML beside the clipboard's text for the next rich paste, with
  /// that text (obf-1174); null as if it held none.
  ({String text, String html})? clipboardWithHtml;

  /// How often the clipboard's HTML was read.
  var htmlReads = 0;

  FakePhotos({this.nextPhoto, this.nextPicked = const []});

  /// Another app shares [item] while the app runs.
  void share(SharedItem item) {
    waiting.add(item);
    _arrived.add(null);
  }

  @override
  bool get available => true;

  @override
  bool get pickable => true;

  @override
  Future<Uint8List?> takePhoto() {
    taken++;
    return camera?.future ?? Future.value(nextPhoto);
  }

  @override
  Future<List<Uint8List>> pickPhotos() async {
    picks++;
    return picker?.future ?? nextPicked;
  }

  @override
  bool get pasteable => true;

  @override
  Future<SharedItem?> takeClipboard() async {
    pastes++;
    return clipboard;
  }

  @override
  Future<SharedItem?> takeShared() async =>
      waiting.isEmpty ? null : waiting.removeAt(0);

  @override
  Stream<void> get sharedArrived => _arrived.stream;

  @override
  Future<PhotoSaved> savePhoto(String path, String name, String type) async {
    saved[name] = File(path).readAsBytesSync();
    return saves;
  }

  @override
  Future<bool> copyPhoto(String path, String type) async {
    copied.add((path: path, type: type));
    return copies;
  }

  @override
  Future<bool> copyHtml(String text, String html) async {
    copiedHtml.add((text: text, html: html));
    return copiesHtml;
  }

  @override
  Future<({String text, String html})?> clipboardHtml() async {
    htmlReads++;
    return clipboardWithHtml;
  }
}
