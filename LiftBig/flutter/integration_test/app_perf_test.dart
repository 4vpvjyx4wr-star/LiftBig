// Frame timing for startup and the busiest scrolls.
//
// Run on a device in profile mode:
//   flutter drive --profile \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/app_perf_test.dart
// Summaries are written to build/<name>.timeline_summary.json.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liftbig/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.bySemanticsLabel(label).last);
    await settle(tester);
  }

  Future<void> scrollDownAndBack(WidgetTester tester) async {
    final list = find.byType(Scrollable).first;
    for (var i = 0; i < 4; i++) {
      await tester.fling(list, const Offset(0, -600), 2400);
      await settle(tester);
    }
    for (var i = 0; i < 4; i++) {
      await tester.fling(list, const Offset(0, 600), 2400);
      await settle(tester);
    }
  }

  testWidgets('startup reaches the first screen', (tester) async {
    await binding.traceAction(() async {
      app.main();
      await settle(tester);
    }, reportKey: 'startup');
    expect(find.byType(MaterialApp), findsOneWidget);
    final welcome = find.text('Continue');
    if (welcome.evaluate().isNotEmpty) {
      await tester.tap(welcome.first);
      await settle(tester);
    }
  });

  testWidgets('tab switches and scrolling stay smooth', (tester) async {
    app.main();
    await settle(tester);
    final welcome = find.text('Continue');
    if (welcome.evaluate().isNotEmpty) {
      await tester.tap(welcome.first);
      await settle(tester);
    }

    await binding.traceAction(() async {
      for (final tab in ['Progress', 'Plans', 'Library', 'Home']) {
        await openTab(tester, tab);
      }
    }, reportKey: 'tab_switches');

    await openTab(tester, 'Plans');
    await binding.traceAction(() => scrollDownAndBack(tester), reportKey: 'plans_scroll');

    await openTab(tester, 'Library');
    await binding.traceAction(() => scrollDownAndBack(tester), reportKey: 'library_scroll');

    await openTab(tester, 'Progress');
    await binding.traceAction(() => scrollDownAndBack(tester), reportKey: 'progress_scroll');
  });
}
