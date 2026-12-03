import 'dart:io';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'folder_import.dart';
import 'import_run.dart';

/// The look before an Import of passwords (obf-1199), as a job for a
/// [JobRunner]: it lists nothing and fills in no earlier Import, as a
/// file of passwords has no paths to match.
LongWork<Looked<Object?>> passwordsLook() =>
    (store, folders, progress, stop) async => (listed: null, earlier: null);

/// Reads the CSV export of passwords at [path], the picker's copy of the
/// file [name] the person picked, and makes a Login of each of its rows
/// in a new Area named [areaName] (obf-1199, [Imports.passwords]), as a
/// job for a [JobRunner] (obf-1061). A file larger than
/// [Imports.maxPasswordBytes] is not read but counted as too large. The
/// copy is deleted once read, also when the Import fails: it holds the
/// passwords as plain text. It is read at once, where the job runs: in an
/// isolate of its own in the app.
ImportWork passwordsImport(String path, String name, String areaName) =>
    (store, folders, progress, stop) async {
      try {
        final file = File(path);
        if (file.lengthSync() > Imports.maxPasswordBytes) {
          return const ImportSummary(
            areaId: null,
            notes: 0,
            notText: 0,
            tooLarge: 1,
          );
        }
        return Imports(store).passwords(
          areaName,
          ImportFile(name, null, file.readAsBytesSync()),
          progress: progress,
          stop: stop,
        );
      } finally {
        await dropPickedCopy(path);
      }
    };

/// Deletes the picker's copy of a file at [path], a file of the app's
/// cache, at once; never fails.
Future<void> dropPickedCopy(String path) async {
  try {
    File(path).deleteSync();
  } on FileSystemException {
    // Gone already.
  }
}
