import 'package:flutter_driver/flutter_driver.dart' as driver;
import 'package:integration_test/integration_test_driver.dart';

/// Writes one timeline summary per traced action in app_perf_test.dart.
Future<void> main() {
  return integrationDriver(
    responseDataCallback: (data) async {
      if (data == null) return;
      for (final entry in data.entries) {
        final timeline = driver.Timeline.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
        final summary = driver.TimelineSummary.summarize(timeline);
        await summary.writeTimelineToFile(entry.key, pretty: true, includeSummary: true);
      }
    },
  );
}
