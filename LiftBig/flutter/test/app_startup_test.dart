import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/backup/journal_snapshot_store.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/rest/rest_notifications.dart';
import 'package:liftbig/startup/app_startup.dart';
import 'package:liftbig/startup/startup_error_log.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('opens the journal when Firebase and notifications hang', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final startup = AppStartup(
      initializeFirebase: () => Completer<bool>().future,
      createJournal: () => JournalRepository(db),
      createNotifications: _HangingNotifications.new,
      snapshotStore: MemoryJournalSnapshotStore(),
      snapshotDebounce: Duration.zero,
      firebaseTimeout: const Duration(milliseconds: 30),
      notificationsTimeout: const Duration(milliseconds: 30),
      sqliteTimeout: const Duration(seconds: 2),
    );

    final session = await startup.run();
    addTearDown(session.dispose);
    expect(session.themeId, isNull);
    expect(session.sync.firebaseReady, isFalse);
  });

  test('first SQLite hang throws JournalOpenException', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final log = StartupErrorLog(store: MemoryStartupErrorStore());
    final startup = AppStartup(
      initializeFirebase: () async => false,
      createJournal: () => _HangingJournal(db),
      createNotifications: NoOpRestNotificationScheduler.new,
      errorLog: log,
      snapshotStore: MemoryJournalSnapshotStore(),
      sqliteTimeout: const Duration(milliseconds: 30),
    );

    await expectLater(startup.run(), throwsA(isA<JournalOpenException>()));
    expect(await log.readLastStartError(), contains('TimeoutException'));
  });

  test('a journal that will not open throws JournalOpenException', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final startup = AppStartup(
      initializeFirebase: () async => false,
      createJournal: () => _BrokenJournal(db),
      createNotifications: NoOpRestNotificationScheduler.new,
      snapshotStore: MemoryJournalSnapshotStore(),
      sqliteTimeout: const Duration(seconds: 2),
    );

    await expectLater(startup.run(), throwsA(isA<JournalOpenException>()));
  });
}

class _BrokenJournal extends JournalRepository {
  _BrokenJournal(super.db);

  @override
  Future<String?> loadColorThemeId() async {
    throw StateError('database will not open');
  }
}

class _HangingJournal extends JournalRepository {
  _HangingJournal(super.db);

  @override
  Future<String?> loadColorThemeId() => Completer<String?>().future;
}

class _HangingNotifications extends NoOpRestNotificationScheduler {
  @override
  Future<void> initialize() => Completer<void>().future;
}
