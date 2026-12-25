import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/date_key.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/model/journal_day.dart';
import 'package:liftbig/reminder/daily_lift_notifications.dart';
import 'package:liftbig/rest/rest_timer_controller.dart';
import 'package:liftbig/sync/sync_controller.dart';
import 'package:liftbig/theme.dart';
import 'package:liftbig/ui/app_shell.dart';
import 'package:liftbig/ui/rest_timer_scope.dart';

void main() {
  Future<void> pumpShell(
    WidgetTester tester, {
    required JournalRepository journal,
    required SyncController sync,
    required RestTimerController restTimer,
    required LiftBigThemeController themes,
  }) async {
    tester.view.physicalSize = const Size(400, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      RestTimerScope(
        controller: restTimer,
        child: MaterialApp(
          theme: buildLiftBigTheme(),
          home: AppShell(
            journal: journal,
            sync: sync,
            dailyReminder: NoOpDailyLiftReminderScheduler(),
            themes: themes,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('returning users skip Welcome, and Settings can show it again', (
    tester,
  ) async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    final sync = SyncController(journal: journal, firebaseReady: false);
    addTearDown(() async {
      sync.dispose();
      await journal.db.close();
    });
    await sync.load();
    await journal.setWelcomeDismissed();
    final today = todayKey();
    await journal.replaceDay(
      JournalDay(
        dateKey: today,
        updatedAt: '2026-10-01T12:00:00.000Z',
        exercises: [
          JournalExercise(
            id: 'ex1',
            sortOrder: 0,
            name: 'Bench Press',
            sets: const [
              JournalSet(id: 's1', sortOrder: 0, reps: '5', weight: '135'),
            ],
          ),
        ],
      ),
    );

    final restTimer = RestTimerController(journal: journal);
    final themes = LiftBigThemeController();
    addTearDown(restTimer.dispose);
    addTearDown(themes.dispose);
    await restTimer.load();

    await pumpShell(
      tester,
      journal: journal,
      sync: sync,
      restTimer: restTimer,
      themes: themes,
    );

    expect(find.text('Start with a plan'), findsNothing);
    expect(find.text('Bench Press'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.text('How LiftBig works / FAQ'), findsOneWidget);

    await tester.tap(find.text('How LiftBig works / FAQ'));
    await tester.pumpAndSettle();
    expect(find.text('How LiftBig works'), findsOneWidget);
    expect(find.text('Logging a day'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Welcome'));
    await tester.pumpAndSettle();
    expect(find.text('Start with a plan'), findsOneWidget);
    expect(find.text('Quiz match'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Start with a plan'), findsNothing);
    expect(find.text('Bench Press'), findsOneWidget);
    expect(await journal.isWelcomeDismissed(), isTrue);
    expect(
      (await journal.allDays()).single.exercises.single.name,
      'Bench Press',
    );
  });

  testWidgets('new users still see Welcome until they dismiss it', (
    tester,
  ) async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    final sync = SyncController(journal: journal, firebaseReady: false);
    addTearDown(() async {
      sync.dispose();
      await journal.db.close();
    });
    await sync.load();

    final restTimer = RestTimerController(journal: journal);
    final themes = LiftBigThemeController();
    addTearDown(restTimer.dispose);
    addTearDown(themes.dispose);
    await restTimer.load();

    await pumpShell(
      tester,
      journal: journal,
      sync: sync,
      restTimer: restTimer,
      themes: themes,
    );

    expect(find.text('Start with a plan'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Start with a plan'), findsNothing);
    expect(await journal.isWelcomeDismissed(), isTrue);
  });
}
