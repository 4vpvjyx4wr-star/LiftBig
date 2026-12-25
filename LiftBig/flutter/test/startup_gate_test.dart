import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/backup/journal_snapshot_store.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/main.dart';
import 'package:liftbig/rest/rest_notifications.dart';
import 'package:liftbig/startup/app_startup.dart';
import 'package:liftbig/startup/startup_error_log.dart';
import 'package:liftbig/ui/startup_gate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shows the branded loading screen before bootstrap finishes', (
    tester,
  ) async {
    final started = Completer<StartupSession>();
    final log = StartupErrorLog(store: MemoryStartupErrorStore());
    await tester.pumpWidget(
      StartupGate(
        startup: _FnStartup(() => started.future),
        errorLog: log,
        builder: (_) => const SizedBox.shrink(),
      ),
    );
    expect(find.byKey(const Key('startup-loading')), findsOneWidget);
    expect(find.text('LIFTBIG'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('database failure shows Retry and the last start error', (
    tester,
  ) async {
    final log = StartupErrorLog(store: MemoryStartupErrorStore());
    await log.record('previous launch hung');
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      StartupGate(
        startup: AppStartup(
          initializeFirebase: () async => false,
          createJournal: () => _BrokenJournal(db),
          createNotifications: NoOpRestNotificationScheduler.new,
          errorLog: log,
          snapshotStore: MemoryJournalSnapshotStore(),
        ),
        errorLog: log,
        builder: (_) => const Text('ready'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('startup-error')), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Last start failed'), findsOneWidget);
    expect(find.textContaining('previous launch hung'), findsOneWidget);
    expect(
      find.textContaining('The journal could not be opened'),
      findsOneWidget,
    );
  });

  testWidgets('Retry opens the journal after a failed start', (tester) async {
    var attempts = 0;
    final log = StartupErrorLog(store: MemoryStartupErrorStore());
    late AppDatabase db;
    await tester.pumpWidget(
      StartupGate(
        startup: AppStartup(
          initializeFirebase: () async => false,
          createJournal: () {
            attempts += 1;
            db = AppDatabase(NativeDatabase.memory());
            if (attempts == 1) return _BrokenJournal(db);
            return JournalRepository(db);
          },
          createNotifications: NoOpRestNotificationScheduler.new,
          errorLog: log,
          snapshotStore: MemoryJournalSnapshotStore(),
          snapshotDebounce: Duration.zero,
        ),
        errorLog: log,
        builder: (session) {
          addTearDown(session.journal.db.close);
          return LiftBigApp(
            journal: session.journal,
            sync: session.sync,
            restTimer: session.restTimer,
            dailyReminder: session.dailyReminder,
            initialThemeId: session.themeId,
          );
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.byKey(const Key('startup-retry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LiftBigApp), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    // Post-frame StoreKit refresh is timed; drain that timer before dispose.
    await tester.pump(const Duration(seconds: 9));
  });
}

class _BrokenJournal extends JournalRepository {
  _BrokenJournal(super.db);

  @override
  Future<String?> loadColorThemeId() async {
    throw StateError('database will not open');
  }
}

class _FnStartup extends AppStartup {
  _FnStartup(this._run)
    : super(
        initializeFirebase: () async => false,
        createNotifications: NoOpRestNotificationScheduler.new,
      );

  final Future<StartupSession> Function() _run;

  @override
  Future<StartupSession> run() => _run();
}
