import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'startup_error_store.dart';

const startupErrorLogFileName = 'liftbig-last-start.log';

StartupErrorStore createPlatformStartupErrorStore() => FileStartupErrorStore();

/// Writes the last Flutter error next to the journal in app documents.
class FileStartupErrorStore implements StartupErrorStore {
  FileStartupErrorStore({Future<File> Function()? file})
    : _file = file ?? _defaultFile;

  final Future<File> Function() _file;

  static Future<File> _defaultFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$startupErrorLogFileName');
  }

  @override
  Future<void> write(String text) async {
    try {
      final file = await _file();
      await file.writeAsString(text, flush: true);
    } catch (_) {}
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

  @override
  Future<void> clear() async {
    try {
      final file = await _file();
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
