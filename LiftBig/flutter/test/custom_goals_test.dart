import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/model/journal_day.dart';
import 'package:liftbig/progress/custom_goals.dart';
import 'package:liftbig/progress/exercise_forecast.dart';
import 'package:liftbig/theme.dart';
import 'package:liftbig/ui/progress_page.dart';

JournalDay benchDay(
  String dateKey,
  String weight, {
  String reps = '8',
  String name = 'Bench Press',
  String? libraryId,
}) {
  return JournalDay(
    dateKey: dateKey,
    updatedAt: '${dateKey}T00:00:00.000Z',
    exercises: [
      JournalExercise(
        id: 'bench-$dateKey',
        sortOrder: 0,
        name: name,
        libraryId: libraryId,
        sets: [
          JournalSet(
            id: 'set-$dateKey',
            sortOrder: 0,
            reps: reps,
            weight: weight,
            checked: true,
          ),
        ],
      ),
    ],
  );
}

void main() {
  test(
    'custom goals round-trip through local_settings and sync keys',
    () async {
      final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
      addTearDown(journal.db.close);

      expect(
        cloudSyncedPreferenceKeys.contains(SettingKeys.customGoalsJson),
        isTrue,
      );
      expect(await journal.customGoals(), isEmpty);

      final added = await journal.addCustomGoal(
        lift: 'Bench Press',
        libraryId: 'bench-press',
        targetWeightLbs: 225,
        note: 'Two plates',
      );
      expect(added.lift, 'Bench Press');
      expect(added.targetWeightLbs, 225);
      expect(added.note, 'Two plates');

      final stored = await journal.customGoals();
      expect(stored, hasLength(1));
      expect(stored.single.id, added.id);
      expect(stored.single.libraryId, 'bench-press');

      final edited = await journal.updateCustomGoal(
        id: added.id,
        lift: 'Bench Press',
        libraryId: 'bench-press',
        targetWeightLbs: 245,
        note: 'Paused',
      );
      expect(edited, isNotNull);
      expect(edited!.targetWeightLbs, 245);
      expect(edited.note, 'Paused');
      expect((await journal.customGoals()).single.targetWeightLbs, 245);

      await journal.deleteCustomGoal(added.id);
      expect(await journal.customGoals(), isEmpty);
    },
  );

  test('progress ratio uses the best working set and clamps at the target', () {
    const goal = CustomGoal(
      id: 'g1',
      lift: 'Bench Press',
      libraryId: 'bench-press',
      targetWeightLbs: 225,
    );
    expect(customGoalProgress(const [], goal).ratio, 0);
    expect(customGoalProgress(const [], goal).currentLbs, 0);

    final halfway = customGoalProgress([
      benchDay('2026-01-01', '180', libraryId: 'bench-press'),
    ], goal);
    expect(halfway.currentLbs, 180);
    expect(halfway.ratio, closeTo(180 / 225, 1e-9));
    expect(halfway.reached, isFalse);

    final over = customGoalProgress([
      benchDay('2026-01-01', '185', libraryId: 'bench-press'),
      benchDay('2026-01-08', '230', libraryId: 'bench-press'),
    ], goal);
    expect(over.currentLbs, 230);
    expect(over.ratio, 1);
    expect(over.reached, isTrue);
  });

  test(
    'projection steps recent sessions until the target and needs history',
    () {
      const goal = CustomGoal(
        id: 'g1',
        lift: 'Bench Press',
        targetWeightLbs: 105,
      );

      final none = projectCustomGoal(goal: goal, days: const []);
      expect(none.kind, CustomGoalProjectionKind.noHistory);
      expect(none.sessionsRemaining, isNull);
      expect(none.hasHistory, isFalse);

      final days = [
        benchDay('2026-01-01', '100'),
        benchDay('2026-01-08', '100'),
      ];
      final history = historySetsForLoggedLift(
        days,
        exerciseName: 'Bench Press',
      );
      final predicted = predictFutureLiftSessions(
        exerciseName: 'Bench Press',
        history: history,
        steps: 12,
      );
      var expectedRemaining = 0;
      for (var i = 0; i < predicted.length; i++) {
        if (predicted[i].weightLbs + 1e-6 >= 105) {
          expectedRemaining = i + 1;
          break;
        }
      }
      expect(expectedRemaining, greaterThan(0));

      final projection = projectCustomGoal(
        goal: goal,
        days: days,
        today: DateTime(2026, 1, 8),
      );
      expect(projection.kind, CustomGoalProjectionKind.projected);
      expect(projection.sessionsRemaining, expectedRemaining);
      expect(projection.averageDaysBetweenSessions, closeTo(7, 1e-9));
      expect(projection.calendarDays, isNotNull);
      expect(projection.calendarDays, expectedRemaining * 7);
      expect(projection.estimatedDateKey, isNotNull);

      final reached = projectCustomGoal(
        goal: const CustomGoal(
          id: 'g2',
          lift: 'Bench Press',
          targetWeightLbs: 100,
        ),
        days: days,
      );
      expect(reached.kind, CustomGoalProjectionKind.reached);
      expect(reached.sessionsRemaining, 0);
    },
  );

  test('one session of a lift cannot invent a calendar estimate', () {
    const goal = CustomGoal(
      id: 'g1',
      lift: 'Bench Press',
      targetWeightLbs: 105,
    );
    final projection = projectCustomGoal(
      goal: goal,
      days: [benchDay('2026-01-01', '100')],
      today: DateTime(2026, 1, 1),
    );
    expect(projection.kind, CustomGoalProjectionKind.projected);
    expect(projection.sessionsRemaining, isNotNull);
    expect(projection.calendarDays, isNull);
  });

  testWidgets('Up Next lists a custom goal first and supports add and edit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    addTearDown(journal.db.close);
    await journal.replaceDay(benchDay('2026-12-01', '185'));
    await journal.addCustomGoal(
      lift: 'Bench Press',
      targetWeightLbs: 225,
      note: 'Two plates',
    );

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLiftBigTheme(),
          home: Scaffold(body: ProgressPage(journal: journal)),
        ),
      );
      for (
        var i = 0;
        i < 20 &&
            find.byType(CircularProgressIndicator).evaluate().length == 1 &&
            find.text('Up Next').evaluate().isEmpty;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(find.text('Up Next'), findsOneWidget);
    expect(find.text('Bench Press · 225 lb'), findsOneWidget);
    expect(find.text('Two plates'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);

    await tester.tap(find.text('Bench Press · 225 lb'));
    await tester.pumpAndSettle();
    expect(find.textContaining('sessions remaining'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('a custom goal with no lift history says so', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    addTearDown(journal.db.close);
    await journal.replaceDay(benchDay('2026-12-01', '185'));
    await journal.addCustomGoal(lift: 'Overhead Press', targetWeightLbs: 135);

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLiftBigTheme(),
          home: Scaffold(body: ProgressPage(journal: journal)),
        ),
      );
      for (var i = 0; i < 20 && find.text('Up Next').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    await tester.tap(find.text('Overhead Press · 135 lb'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No history yet for Overhead Press'),
      findsOneWidget,
    );
  });
}
