import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/rest/rest_timer_controller.dart';
import 'package:liftbig/theme.dart';
import 'package:liftbig/ui/day_page.dart';
import 'package:liftbig/ui/rest_timer_banner.dart';
import 'package:liftbig/ui/rest_timer_scope.dart';

void main() {
  testWidgets('the date timer starts a rest, then opens the rest menu', (
    tester,
  ) async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    final restTimer = RestTimerController(journal: journal);
    addTearDown(() async {
      restTimer.dispose();
      await journal.db.close();
    });

    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      RestTimerScope(
        controller: restTimer,
        child: MaterialApp(
          theme: buildLiftBigTheme(),
          home: DayPage(journal: journal, dateKey: '2026-11-10'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(restTimer.isActive, isFalse);
    await tester.tap(find.byTooltip('Start Rest'));
    for (var i = 0; i < 20 && !restTimer.isActive; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
    await tester.pump();
    expect(restTimer.isActive, isTrue);
    expect(find.text('Pause'), findsNothing);

    await tester.tap(find.byIcon(Icons.timer_outlined));
    for (var i = 0; i < 15 && find.text('Pause').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Reset'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Dismiss'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(restTimer.isRunning, isTrue);
  });

  testWidgets('lift tools stay under the date and out of the log', (
    tester,
  ) async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    final restTimer = RestTimerController(journal: journal);
    addTearDown(() async {
      restTimer.dispose();
      await journal.db.close();
    });

    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      RestTimerScope(
        controller: restTimer,
        child: MaterialApp(
          theme: buildLiftBigTheme(),
          home: DayPage(
            journal: journal,
            dateKey: '2026-11-10',
            underShellHeader: true,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Start Workout'), findsNothing);
    expect(find.byTooltip('Assign a Plan'), findsOneWidget);
    expect(find.byTooltip('Add lift'), findsOneWidget);
    expect(find.byTooltip('Calculator'), findsOneWidget);
    expect(find.byTooltip('Plate Calculator'), findsOneWidget);
    expect(find.byTooltip('1RM Calculator'), findsOneWidget);
    expect(find.byTooltip('Notes'), findsOneWidget);
    expect(find.byTooltip('Clear Day'), findsNothing);
    expect(find.byTooltip('Start Workout'), findsNothing);

    final date = tester.getTopLeft(find.text('November 10, 2026'));
    final add = tester.getTopLeft(find.byTooltip('Add lift'));
    final plan = tester.getTopLeft(find.byTooltip('Assign a Plan'));
    final notes = tester.getTopLeft(find.byTooltip('Notes'));
    final calculator = tester.getTopLeft(find.byTooltip('Calculator'));
    final plates = tester.getTopLeft(find.byTooltip('Plate Calculator'));
    final orm = tester.getTopLeft(find.byTooltip('1RM Calculator'));
    expect(add.dy, greaterThan(date.dy));
    expect(plan.dy, greaterThan(date.dy));
    expect(add.dx, lessThan(40));
    expect(add.dx, lessThan(plan.dx));
    expect(plan.dx, lessThan(notes.dx));
    expect(notes.dx, lessThan(calculator.dx));
    expect(calculator.dx, lessThan(plates.dx));
    expect(plates.dx, lessThan(orm.dx));
    expect(add.dy, closeTo(plan.dy, 1));
    expect(orm.dy, closeTo(add.dy, 1));

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Add lift'), findsOneWidget);
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Clear Day'), findsOneWidget);
    expect(find.text('Notes'), findsWidgets);
  });

  testWidgets('the header add button opens the exercise sheet', (tester) async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    final restTimer = RestTimerController(journal: journal);
    addTearDown(() async {
      restTimer.dispose();
      await journal.db.close();
    });

    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      RestTimerScope(
        controller: restTimer,
        child: MaterialApp(
          theme: buildLiftBigTheme(),
          home: DayPage(
            journal: journal,
            dateKey: '2026-11-10',
            underShellHeader: true,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final pageName = tester.widget<TextField>(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Exercise Name',
      ),
    );
    expect(pageName.focusNode?.hasFocus, isFalse);

    await tester.tap(find.byTooltip('Add lift'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Pick a common lift or type a name.'), findsNothing);
    expect(find.text('Add Exercise'), findsWidgets);
    expect(find.text('Bench Press'), findsWidgets);
    expect(pageName.focusNode?.hasFocus, isFalse);
  });

  testWidgets('anchored rest sits in one compact row with the date', (
    tester,
  ) async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    final restTimer = RestTimerController(journal: journal);
    addTearDown(() async {
      restTimer.dispose();
      await journal.db.close();
    });

    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      RestTimerScope(
        controller: restTimer,
        child: MaterialApp(
          theme: buildLiftBigTheme(),
          home: DayPage(
            journal: journal,
            dateKey: '2026-11-10',
            underShellHeader: true,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    restTimer
        .start(exerciseId: 'bench', exerciseName: 'Bench Press', fullSeconds: 90)
        .then((_) => restTimer.setChrome(RestTimerChrome.anchored));
    for (var i = 0; i < 40 && !restTimer.showsAnchored; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump();
    expect(restTimer.showsAnchored, isTrue);
    expect(find.byType(AnchoredRestTimer), findsOneWidget);
    expect(find.byType(OverflowBox), findsNothing);

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.toolbarHeight, 48);
    expect(appBar.toolbarHeight, isNot(112));

    final date = tester.getRect(find.text('November 10, 2026'));
    final rest = tester.getRect(find.byType(AnchoredRestTimer));
    expect(date.center.dy, closeTo(rest.center.dy, 4));
    expect(rest.left, greaterThan(date.left));
    expect((date.center.dy - rest.center.dy).abs(), lessThan(8));

    final add = tester.getTopLeft(find.byTooltip('Add lift'));
    expect(add.dy, greaterThan(date.bottom - 1));

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
