import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'journal_snapshot_store.dart';

JournalSnapshotStore createPlatformJournalSnapshotStore() =>
    FileJournalSnapshotStore();

/// Writes the rolling backup next to the journal in app documents.
class FileJournalSnapshotStore implements JournalSnapshotStore {
  FileJournalSnapshotStore({Future<File> Function()? file})
    : _file = file ?? _defaultFile;

  final Future<File> Function() _file;

  static Future<File> _defaultFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$journalSnapshotFileName');
  }

  @override
  Future<void> write(String json) async {
    final file = await _file();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
  }

  @override
  Future<String?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final text = (await file.readAsString()).trim();
      return text.isEmpty ? null : text;
    } catch (_) {
      return null;
    }
  }
}

/// Drops the default Drift file so a corrupt journal can be recreated.
Future<void> wipeDefaultJournalFiles() async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final file = File('${dir.path}/liftbig.sqlite$suffix');
      if (await file.exists()) await file.delete();
    }
  } catch (_) {}
}
