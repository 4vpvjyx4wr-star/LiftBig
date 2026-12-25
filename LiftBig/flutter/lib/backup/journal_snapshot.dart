import 'dart:async';

import '../journal/journal_repository.dart';
import 'backup_parser.dart';
import 'journal_snapshot_store.dart';
import 'journal_snapshot_store_stub.dart'
    if (dart.library.io) 'journal_snapshot_store_io.dart';

export 'journal_snapshot_store.dart';

/// Keeps `liftbig-backup.json` current after successful journal writes.
class JournalSnapshotKeeper {
  JournalSnapshotKeeper({
    required this.journal,
    required this.store,
    this.debounce = const Duration(seconds: 1),
  });

  final JournalRepository journal;
  final JournalSnapshotStore store;
  final Duration debounce;

  Timer? _timer;
  Future<void>? _inFlight;
  var _queued = false;
  var _attached = false;

  void attach() {
    if (_attached) return;
    _attached = true;
    journal.addJournalCommitListener(schedule);
  }

  void schedule() {
    _timer?.cancel();
    if (debounce == Duration.zero) {
      unawaited(writeNow());
      return;
    }
    _timer = Timer(debounce, () {
      unawaited(writeNow());
    });
  }

  Future<void> writeNow() {
    _timer?.cancel();
    final previous = _inFlight;
    if (previous != null) {
      _queued = true;
      return previous;
    }
    final done = _writeLoop();
    _inFlight = done;
    return done;
  }

  Future<void> _writeLoop() async {
    try {
      do {
        _queued = false;
        try {
          final json = await journal.exportBackupJson();
          await store.write(json);
        } catch (_) {}
      } while (_queued);
    } finally {
      _inFlight = null;
    }
  }

  Future<void> flush() async {
    journal.removeJournalCommitListener(schedule);
    _attached = false;
    await writeNow();
  }
}

/// Newest day, tombstone, or settings stamp on a readable journal.
Future<String?> newestReadableJournalStamp(JournalRepository journal) async {
  String? newest;
  void consider(String? stamp) {
    final value = stamp?.trim() ?? '';
    if (value.isEmpty) return;
    if (newest == null || value.compareTo(newest!) > 0) newest = value;
  }

  for (final day in await journal.allDays()) {
    consider(day.updatedAt);
  }
  for (final tomb in (await journal.allTombstones()).values) {
    consider(tomb.deletedAt);
  }
  consider((await journal.localCloudSettings())?.updatedAt);
  return newest;
}

/// Newest day or settings stamp inside a parsed snapshot.
///
/// Snapshot `exportedAt` is left out: it is written after the last journal
/// stamp, so using it would make every snapshot look newer than a readable
/// database that already has the same days.
String? snapshotContentStamp(ParsedBackup backup) {
  String? newest;
  void consider(String? stamp) {
    final value = stamp?.trim() ?? '';
    if (value.isEmpty) return;
    if (newest == null || value.compareTo(newest!) > 0) newest = value;
  }

  for (final day in backup.days) {
    consider(day.updatedAt);
  }
  return newest;
}

/// True when [snapshotStamp] is strictly newer than a readable [databaseStamp].
///
/// A readable database with no stamp loses to any snapshot stamp. Equal stamps
/// keep the database.
bool snapshotIsNewerThanDatabase(String? snapshotStamp, String? databaseStamp) {
  final snapshot = snapshotStamp?.trim() ?? '';
  if (snapshot.isEmpty) return false;
  final database = databaseStamp?.trim() ?? '';
  if (database.isEmpty) return true;
  return snapshot.compareTo(database) > 0;
}

typedef RestoreJournalFactory = JournalRepository Function();
typedef WipeJournalFiles = Future<void> Function();

/// Restores [store] into a new journal when the snapshot is usable.
///
/// When the existing database is still readable, restore only if the snapshot
/// content stamp is newer. When it is not readable, restore any parseable
/// snapshot after wiping the default SQLite files.
Future<JournalRepository?> restoreJournalFromSnapshot({
  required JournalSnapshotStore store,
  required RestoreJournalFactory createJournal,
  required Duration sqliteTimeout,
  WipeJournalFiles? wipeUnreadableDatabase,
}) async {
  final text = await store.read();
  if (text == null || text.trim().isEmpty) return null;

  final ParsedBackup parsed;
  try {
    parsed = parseLiftBigBackup(text);
  } catch (_) {
    return null;
  }

  final snapshotStamp = snapshotContentStamp(parsed);

  JournalRepository? probe;
  var readable = false;
  String? databaseStamp;
  try {
    probe = createJournal();
    databaseStamp = await newestReadableJournalStamp(probe)
        .timeout(sqliteTimeout);
    readable = true;
  } catch (_) {
    readable = false;
  }

  if (readable) {
    if (!snapshotIsNewerThanDatabase(snapshotStamp, databaseStamp)) {
      try {
        await probe!.db.close();
      } catch (_) {}
      return null;
    }
    try {
      final local = await probe!.allDays();
      final ready = dropStaleBackupDays(parsed, {
        for (final day in local) day.dateKey: day.updatedAt,
      });
      await probe.importBackup(ready);
      return probe;
    } catch (_) {
      try {
        await probe?.db.close();
      } catch (_) {}
      return null;
    }
  }

  try {
    await probe?.db.close();
  } catch (_) {}
  await (wipeUnreadableDatabase ?? wipeDefaultJournalFiles)();
  final restored = createJournal();
  try {
    await restored.importBackup(parsed);
    return restored;
  } catch (_) {
    try {
      await restored.db.close();
    } catch (_) {}
    return null;
  }
}
