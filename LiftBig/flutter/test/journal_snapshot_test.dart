import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/backup/backup_parser.dart';
import 'package:liftbig/backup/journal_snapshot.dart';
import 'package:liftbig/backup/journal_snapshot_store_io.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/model/journal_day.dart';
import 'package:liftbig/rest/rest_notifications.dart';
import 'package:liftbig/startup/app_startup.dart';

JournalDay _day({
  required String dateKey,
  required String updatedAt,
  String name = 'Squat',
}) {
  return JournalDay(
    dateKey: dateKey,
    updatedAt: updatedAt,
    exercises: [
      JournalExercise(
        id: 'ex-$dateKey',
        sortOrder: 0,
        name: name,
        sets: [
          JournalSet(
            id: 'set-$dateKey',
            sortOrder: 0,
            reps: '5',
            weight: '225',
          ),
        ],
      ),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('writes liftbig-backup.json after a successful journal write', () async {
    final documents = await Directory.systemTemp.createTemp('liftbig-snap');
    addTearDown(() => documents.delete(recursive: true));
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final journal = JournalRepository(db);
    final store = FileJournalSnapshotStore(
      file: () async => File('${documents.path}/$journalSnapshotFileName'),
    );
    final keeper = JournalSnapshotKeeper(
      journal: journal,
      store: store,
      debounce: Duration.zero,
    );
    keeper.attach();

    await journal.replaceDay(
      _day(dateKey: '2026-10-01', updatedAt: '2026-10-01T10:00:00.000Z'),
    );
    await Future<void>.delayed(Duration.zero);
    await keeper.writeNow();

    final file = File('${documents.path}/liftbig-backup.json');
    expect(await file.exists(), isTrue);
    final parsed = parseLiftBigBackup(await file.readAsString());
    expect(parsed.days.single.exercises.single.name, 'Squat');
  });

  test('restores a newer snapshot onto a readable older database', () async {
    final store = MemoryJournalSnapshotStore();
    final sourceDb = AppDatabase(NativeDatabase.memory());
    addTearDown(sourceDb.close);
    final source = JournalRepository(sourceDb);
    await source.replaceDay(
      _day(dateKey: '2026-10-02', updatedAt: '2026-10-02T12:00:00.000Z'),
    );
    await store.write(await source.exportBackupJson());

    final liveDb = AppDatabase(NativeDatabase.memory());
    addTearDown(liveDb.close);
    final live = JournalRepository(liveDb);
    await live.replaceDay(
      _day(
        dateKey: '2026-10-01',
        updatedAt: '2026-10-01T10:00:00.000Z',
        name: 'Bench Press',
      ),
    );

    final restored = await restoreJournalFromSnapshot(
      store: store,
      createJournal: () => live,
      sqliteTimeout: const Duration(seconds: 2),
      wipeUnreadableDatabase: () async {},
    );

    expect(restored, same(live));
    final days = await live.allDays();
    expect(
      days.map((day) => day.dateKey),
      containsAll(['2026-10-01', '2026-10-02']),
    );
    expect(
      days
          .firstWhere((day) => day.dateKey == '2026-10-02')
          .exercises
          .single
          .name,
      'Squat',
    );
  });

  test('does not restore a snapshot older than a readable database', () async {
    final store = MemoryJournalSnapshotStore();
    final sourceDb = AppDatabase(NativeDatabase.memory());
    addTearDown(sourceDb.close);
    final source = JournalRepository(sourceDb);
    await source.replaceDay(
      _day(dateKey: '2026-10-01', updatedAt: '2026-10-01T10:00:00.000Z'),
    );
    await store.write(await source.exportBackupJson());

    final sqlite = File(
      '${Directory.systemTemp.path}/liftbig-newer-db-${DateTime.now().microsecondsSinceEpoch}.sqlite',
    );
    addTearDown(() {
      if (sqlite.existsSync()) sqlite.deleteSync();
    });
    final liveDb = AppDatabase(NativeDatabase(sqlite));
    final live = JournalRepository(liveDb);
    await live.replaceDay(
      _day(
        dateKey: '2026-10-03',
        updatedAt: '2026-10-03T10:00:00.000Z',
        name: 'Deadlift',
      ),
    );
    await liveDb.close();

    final restored = await restoreJournalFromSnapshot(
      store: store,
      createJournal: () =>
          JournalRepository(AppDatabase(NativeDatabase(sqlite))),
      sqliteTimeout: const Duration(seconds: 2),
      wipeUnreadableDatabase: () async {},
    );

    expect(restored, isNull);
    final check = JournalRepository(AppDatabase(NativeDatabase(sqlite)));
    addTearDown(check.db.close);
    expect(
      (await check.getDay('2026-10-03'))!.exercises.single.name,
      'Deadlift',
    );
    expect(await check.getDay('2026-10-01'), isNull);
  });

  test('restores a snapshot when the database file will not open', () async {
    final dir = await Directory.systemTemp.createTemp('liftbig-corrupt');
    addTearDown(() => dir.delete(recursive: true));
    final dbFile = File('${dir.path}/liftbig.sqlite');
    final store = MemoryJournalSnapshotStore();

    final seed = AppDatabase(NativeDatabase(dbFile));
    final seedJournal = JournalRepository(seed);
    await seedJournal.replaceDay(
      _day(dateKey: '2026-10-04', updatedAt: '2026-10-04T10:00:00.000Z'),
    );
    await store.write(await seedJournal.exportBackupJson());
    await seed.close();
    await dbFile.writeAsString('not a sqlite database');

    var wiped = false;
    final restored = await restoreJournalFromSnapshot(
      store: store,
      createJournal: () =>
          JournalRepository(AppDatabase(NativeDatabase(dbFile))),
      sqliteTimeout: const Duration(seconds: 2),
      wipeUnreadableDatabase: () async {
        wiped = true;
        if (await dbFile.exists()) await dbFile.delete();
      },
    );
    addTearDown(() async {
      await restored?.db.close();
    });

    expect(wiped, isTrue);
    expect(restored, isNotNull);
    expect(
      (await restored!.getDay('2026-10-04'))!.exercises.single.name,
      'Squat',
    );
  });

  test('failed open restores a newer snapshot and continues startup', () async {
    final store = MemoryJournalSnapshotStore();
    final sourceDb = AppDatabase(NativeDatabase.memory());
    addTearDown(sourceDb.close);
    final source = JournalRepository(sourceDb);
    await source.replaceDay(
      _day(dateKey: '2026-10-05', updatedAt: '2026-10-05T10:00:00.000Z'),
    );
    await store.write(await source.exportBackupJson());

    final sqlite = File(
      '${Directory.systemTemp.path}/liftbig-restore-${DateTime.now().microsecondsSinceEpoch}.sqlite',
    );
    addTearDown(() {
      if (sqlite.existsSync()) sqlite.deleteSync();
    });
    final seeded = AppDatabase(NativeDatabase(sqlite));
    await JournalRepository(seeded).replaceDay(
      _day(
        dateKey: '2026-10-01',
        updatedAt: '2026-10-01T10:00:00.000Z',
        name: 'Bench Press',
      ),
    );
    await seeded.close();

    var attempts = 0;
    final startup = AppStartup(
      initializeFirebase: () async => false,
      createJournal: () {
        attempts += 1;
        final db = AppDatabase(NativeDatabase(sqlite));
        if (attempts == 1) return _BrokenJournal(db);
        return JournalRepository(db);
      },
      createNotifications: NoOpRestNotificationScheduler.new,
      snapshotStore: store,
      snapshotDebounce: Duration.zero,
      sqliteTimeout: const Duration(seconds: 2),
      wipeUnreadableDatabase: () async {},
    );

    final session = await startup.run();
    addTearDown(session.dispose);
    expect(
      (await session.journal.getDay('2026-10-05'))!.exercises.single.name,
      'Squat',
    );
    expect(session.themeId, 'default');
  });
}

class _BrokenJournal extends JournalRepository {
  _BrokenJournal(super.db);

  @override
  Future<String?> loadColorThemeId() async {
    throw StateError('database will not open');
  }
}
