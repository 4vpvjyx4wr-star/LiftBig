import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/theme.dart';
import 'package:liftbig/ui/help_page.dart';

void main() {
  testWidgets('help page lists every how-to topic', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(theme: buildLiftBigTheme(), home: const HelpPage()),
    );

    expect(find.text('How LiftBig works'), findsOneWidget);
    expect(
      liftBigHelpTopics.map((topic) => topic.title),
      containsAll([
        'Logging a day',
        'Plans',
        'Paste + AI prompt',
        'Shuffle',
        'Quiz',
        'Rest timer',
        'Progress',
        'Settings and themes',
        'Backup',
        'Offline use',
        'Optional sync',
      ]),
    );
    expect(
      liftBigHelpTopics
          .firstWhere((topic) => topic.title == 'Backup')
          .body
          .length,
      lessThan(180),
    );
    expect(
      liftBigHelpTopics
          .firstWhere((topic) => topic.title == 'Offline use')
          .body
          .length,
      lessThan(120),
    );

    for (final topic in liftBigHelpTopics) {
      await tester.scrollUntilVisible(
        find.text(topic.title),
        300,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text(topic.title), findsOneWidget);
      expect(find.text(topic.body), findsOneWidget);
    }
  });
}
