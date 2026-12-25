import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/theme.dart';
import 'package:liftbig/ui/plans_page.dart';

void main() {
  testWidgets('Plans CTAs stay compact with a 10px gap and 48px buttons', (
    tester,
  ) async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    addTearDown(journal.db.close);

    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildLiftBigTheme(),
        home: Scaffold(body: PlansPage(journal: journal)),
      ),
    );
    for (
      var i = 0;
      i < 80 && find.text('Get a recommendation').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }

    expect(find.text('Get a recommendation'), findsOneWidget);
    expect(find.text('Workout Shuffle'), findsOneWidget);
    expect(find.text('Build Your Own Plan'), findsOneWidget);
    expect(find.text('Paste a plan'), findsOneWidget);

    final recommend = tester.getRect(
      find.widgetWithText(FilledButton, 'Get a recommendation'),
    );
    final shuffle = tester.getRect(
      find.widgetWithText(FilledButton, 'Workout Shuffle'),
    );
    final build = tester.getRect(
      find.widgetWithText(OutlinedButton, 'Build Your Own Plan'),
    );
    final paste = tester.getRect(
      find.widgetWithText(OutlinedButton, 'Paste a plan'),
    );

    expect(recommend.height, closeTo(48, 1));
    expect(shuffle.height, closeTo(48, 1));
    expect(build.height, closeTo(48, 1));
    expect(paste.height, closeTo(48, 1));
    expect(shuffle.top - recommend.bottom, closeTo(10, 1));
    expect(build.top - shuffle.bottom, closeTo(10, 1));
    expect(paste.top - build.bottom, closeTo(10, 1));
  });
}
