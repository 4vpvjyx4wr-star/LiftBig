import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/rest/rest_timer_controller.dart';
import 'package:liftbig/theme.dart';
import 'package:liftbig/ui/day_page.dart';
import 'package:liftbig/ui/rest_timer_scope.dart';

void main() {
  testWidgets('rest ticks do not rebuild the whole Lift page', (tester) async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    final restTimer = RestTimerController(journal: journal);
    addTearDown(journal.db.close);
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      RestTimerScope(
        controller: restTimer,
        child: MaterialApp(
          theme: buildLiftBigTheme(),
          home: DayPage(journal: journal, dateKey: '2026-11-10', underShellHeader: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Not awaited here: the tick timer must belong to the test's fake clock.
    restTimer
        .start(exerciseId: 'bench', exerciseName: 'Bench Press', fullSeconds: 90)
        .then((_) => restTimer.setChrome(RestTimerChrome.anchored));
    for (var i = 0; i < 40 && !restTimer.showsAnchored; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(restTimer.showsAnchored, isTrue);
    expect(tester.takeException(), isNull);

    var ticks = 0;
    void count() => ticks++;
    restTimer.addListener(count);

    final before = tester.widget<AppBar>(find.byType(AppBar));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    final after = tester.widget<AppBar>(find.byType(AppBar));

    expect(ticks, greaterThanOrEqualTo(3));
    expect(identical(before, after), isTrue, reason: 'the page rebuilt on a tick');

    // The countdown tick is a periodic timer; dispose before the test ends.
    restTimer.removeListener(count);
    await tester.pumpWidget(const SizedBox.shrink());
    restTimer.dispose();
  });
}
