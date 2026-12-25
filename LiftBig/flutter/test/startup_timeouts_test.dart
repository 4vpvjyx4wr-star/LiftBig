import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/startup/startup_timeouts.dart';

void main() {
  test('completeWithin returns the value before the timeout', () async {
    expect(
      await completeWithin(Future.value(7), const Duration(seconds: 1)),
      7,
    );
  });

  test('completeWithin throws when the future hangs', () async {
    await expectLater(
      completeWithin(Completer<int>().future, const Duration(milliseconds: 20)),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('completeWithinOr uses the fallback on timeout or error', () async {
    expect(
      await completeWithinOr(
        Completer<int>().future,
        const Duration(milliseconds: 20),
        3,
      ),
      3,
    );
    expect(
      await completeWithinOr(
        Future<int>.error(StateError('nope')),
        const Duration(seconds: 1),
        3,
      ),
      3,
    );
  });
}
