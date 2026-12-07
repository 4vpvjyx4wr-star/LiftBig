import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/date_key.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/model/journal_day.dart';
import 'package:liftbig/progress/lift_progress.dart';
import 'package:liftbig/theme.dart';
import 'package:liftbig/ui/progress_page.dart';

LiftSessionPoint _point(String date, double weight) => LiftSessionPoint(
      dateKey: date,
      maxWeightLbs: weight,
      volumeLbs: weight * 5,
      setCount: 1,
      maxReps: 5,
    );

JournalDay _benchDay(String dateKey, String weight) => JournalDay(
      dateKey: dateKey,
      updatedAt: '${dateKey}T00:00:00.000Z',
      exercises: [
        JournalExercise(
          id: 'bench-$dateKey',
          sortOrder: 0,
          name: 'Bench Press',
          sets: [
            JournalSet(id: 'set-$dateKey', sortOrder: 0, reps: '5', weight: weight, checked: true),
          ],
        ),
      ],
    );

void main() {
  test('levels cost 500 more XP each', () {
    expect(xpForLevel(1), 0);
    expect(xpForLevel(2), 500);
    expect(xpForLevel(3), 1500);
    final level = progressLevel(trainedDays: 6, achievementsEarned: 2, totalVolumeLb: 12500);
    expect(level.xp, 600 + 500 + 120);
    expect(level.level, 2);
    expect(level.xpToNext, 1500 - 1220);
    expect(level.ratio, closeTo((1220 - 500) / 1000, 1e-9));
    expect(progressLevel(trainedDays: 0, achievementsEarned: 0, totalVolumeLb: 0).level, 1);
  });

  test('a record is new only when it beats an earlier session this week', () {
    final today = DateTime(2026, 12, 7);
    final records = liftRecords(
      [
        LiftSeries(name: 'Bench', sessions: [_point('2026-11-20', 185), _point('2026-12-05', 205)]),
        LiftSeries(name: 'Squat', sessions: [_point('2026-12-06', 225)]),
        LiftSeries(name: 'Row', sessions: [_point('2026-10-01', 155), _point('2026-12-06', 135)]),
      ],
      today: today,
    );
    final byName = {for (final record in records) record.name: record};
    expect(byName['Bench']!.isNew, isTrue);
    expect(byName['Bench']!.weightLb, 205);
    expect(byName['Squat']!.isNew, isFalse);
    expect(byName['Row']!.isNew, isFalse);
    expect(byName['Row']!.dateKey, '2026-10-01');
    expect(records.first.name, 'Squat');
  });

  testWidgets('progress shows level, records, and a searchable lift picker', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    addTearDown(journal.db.close);
    final today = DateTime.now();
    await journal.replaceDay(_benchDay(toDateKey(today.subtract(const Duration(days: 20))), '185'));
    await journal.replaceDay(_benchDay(toDateKey(today), '205'));

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildLiftBigTheme(),
          home: Scaffold(body: ProgressPage(journal: journal)),
        ),
      );
      for (var i = 0; i < 20 && find.byType(CircularProgressIndicator).evaluate().length == 1 &&
          find.textContaining('Level').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();

    expect(find.textContaining('Level '), findsWidgets);
    expect(find.text('Records'), findsOneWidget);
    expect(find.text('New!'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Bench Press'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bench Press'));
    await tester.pumpAndSettle();
    expect(find.text('Search your lifts'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'squat');
    await tester.pump();
    expect(find.text('No logged lift matches.'), findsOneWidget);
  });
}
