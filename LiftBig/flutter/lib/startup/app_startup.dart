import 'dart:async';

import '../backup/journal_snapshot.dart';
import '../backup/journal_snapshot_store_stub.dart'
    if (dart.library.io) '../backup/journal_snapshot_store_io.dart';
import '../companion/companion_bridge.dart';
import '../data/app_database.dart';
import '../journal/journal_repository.dart';
import '../reminder/daily_lift_notifications.dart';
import '../rest/rest_notifications.dart';
import '../rest/rest_timer_controller.dart';
import '../sync/firebase_bootstrap.dart';
import '../sync/sync_controller.dart';
import 'startup_error_log.dart';
import 'startup_timeouts.dart';

/// Journal and controllers created after the loading screen is already up.
class StartupSession {
  StartupSession({
    required this.journal,
    required this.sync,
    required this.restTimer,
    required this.dailyReminder,
    required this.notifications,
    this.themeId,
    this.snapshotKeeper,
  });

  final JournalRepository journal;
  final SyncController sync;
  final RestTimerController restTimer;
  final DailyLiftReminderScheduler dailyReminder;
  final RestNotificationScheduler notifications;
  final String? themeId;
  final JournalSnapshotKeeper? snapshotKeeper;

  Future<void> dispose() async {
    await snapshotKeeper?.flush();
    restTimer.dispose();
    sync.dispose();
    await journal.db.close();
  }
}

/// Thrown when SQLite will not open or the first read times out.
class JournalOpenException implements Exception {
  JournalOpenException(this.cause);

  final Object cause;

  @override
  String toString() => 'JournalOpenException: $cause';
}

typedef FirebaseInitializer = Future<bool> Function();
typedef JournalFactory = JournalRepository Function();
typedef NotificationFactory = RestNotificationScheduler Function();

/// Opens the journal and the services the first app frame needs.
///
/// StoreKit and the Pro-aware theme refresh stay off this path. Callers run
/// those after [LiftBigApp] paints.
class AppStartup {
  AppStartup({
    FirebaseInitializer? initializeFirebase,
    JournalFactory? createJournal,
    NotificationFactory? createNotifications,
    this.errorLog,
    this.snapshotStore,
    this.wipeUnreadableDatabase,
    this.firebaseTimeout = startupFirebaseTimeout,
    this.notificationsTimeout = startupNotificationsTimeout,
    this.sqliteTimeout = startupSqliteTimeout,
    this.snapshotDebounce = const Duration(seconds: 1),
  }) : initializeFirebase = initializeFirebase ?? initializeFirebaseIfReady,
       createJournal =
           createJournal ?? (() => JournalRepository(AppDatabase.defaults())),
       createNotifications =
           createNotifications ?? FlutterRestNotificationScheduler.new;

  final FirebaseInitializer initializeFirebase;
  final JournalFactory createJournal;
  final NotificationFactory createNotifications;
  final StartupErrorLog? errorLog;
  final JournalSnapshotStore? snapshotStore;
  final WipeJournalFiles? wipeUnreadableDatabase;
  final Duration firebaseTimeout;
  final Duration notificationsTimeout;
  final Duration sqliteTimeout;
  final Duration snapshotDebounce;

  Future<StartupSession> run() async {
    final firebaseReady = completeWithinOr(
      initializeFirebase(),
      firebaseTimeout,
      false,
    );

    var journal = createJournal();
    String? themeId;
    try {
      themeId = await completeWithin(journal.loadColorThemeId(), sqliteTimeout);
    } catch (error, stack) {
      await errorLog?.record(error, stack);
      try {
        await journal.db.close();
      } catch (_) {}
      final restored = await _restoreAfterFailedOpen();
      if (restored == null) throw JournalOpenException(error);
      journal = restored;
      try {
        themeId = await completeWithin(
          journal.loadColorThemeId(),
          sqliteTimeout,
        );
      } catch (restoreError, restoreStack) {
        await errorLog?.record(restoreError, restoreStack);
        try {
          await journal.db.close();
        } catch (_) {}
        throw JournalOpenException(restoreError);
      }
    }

    final store = snapshotStore ?? createPlatformJournalSnapshotStore();
    final snapshotKeeper = JournalSnapshotKeeper(
      journal: journal,
      store: store,
      debounce: snapshotDebounce,
    );
    snapshotKeeper.attach();
    unawaited(snapshotKeeper.writeNow());

    final notifications = createNotifications();
    try {
      await completeWithin(notifications.initialize(), notificationsTimeout);
    } catch (error, stack) {
      await errorLog?.record(error, stack);
    }

    final restTimer = RestTimerController(
      journal: journal,
      notifications: notifications,
    );
    try {
      await completeWithin(restTimer.load(), sqliteTimeout);
    } catch (error, stack) {
      await errorLog?.record(error, stack);
    }

    final ready = await firebaseReady;
    final sync = SyncController(journal: journal, firebaseReady: ready);
    final dailyReminder = FlutterDailyLiftReminderScheduler(
      restScheduler: notifications,
    );
    return StartupSession(
      journal: journal,
      sync: sync,
      restTimer: restTimer,
      dailyReminder: dailyReminder,
      notifications: notifications,
      themeId: themeId,
      snapshotKeeper: snapshotKeeper,
    );
  }

  Future<JournalRepository?> _restoreAfterFailedOpen() {
    return restoreJournalFromSnapshot(
      store: snapshotStore ?? createPlatformJournalSnapshotStore(),
      createJournal: createJournal,
      sqliteTimeout: sqliteTimeout,
      wipeUnreadableDatabase: wipeUnreadableDatabase,
    );
  }
}

/// Work the first app frame does not need. Sync notifies its listeners when loaded.
Future<void> finishStartup(StartupSession session) async {
  await Future.wait([
    session.sync.load(),
    session.journal.loadWatchCompanionSettings().then(
      CompanionBridge.shared.setWatchCompanions,
    ),
    session.journal.loadDailyLiftReminderSettings().then(
      session.dailyReminder.applySettings,
    ),
    session.snapshotKeeper?.writeNow() ?? Future<void>.value(),
  ]);
}
