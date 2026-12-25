import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/startup/startup_error_log.dart';
import 'package:liftbig/startup/startup_error_store_io.dart';

void main() {
  test('memory log round-trips the last start error', () async {
    final log = StartupErrorLog(store: MemoryStartupErrorStore());
    expect(await log.readLastStartError(), isNull);
    await log.record(StateError('boom'), StackTrace.current);
    final text = await log.readLastStartError();
    expect(text, contains('boom'));
    await log.clear();
    expect(await log.readLastStartError(), isNull);
  });

  test('file log writes beside a provided path', () async {
    final dir = await Directory.systemTemp.createTemp('liftbig-start-log');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/$startupErrorLogFileName');
    final store = FileStartupErrorStore(file: () async => file);
    final log = StartupErrorLog(store: store);
    await log.record('disk-fail');
    expect(await file.readAsString(), contains('disk-fail'));
    expect(await log.readLastStartError(), contains('disk-fail'));
  });

  test(
    'install records FlutterError and PlatformDispatcher failures',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final log = StartupErrorLog(store: MemoryStartupErrorStore());
      final previous = FlutterError.onError;
      final previousPlatform = PlatformDispatcher.instance.onError;
      addTearDown(() {
        FlutterError.onError = previous;
        PlatformDispatcher.instance.onError = previousPlatform;
      });
      log.install();
      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('flutter-fail')),
      );
      await Future<void>.delayed(Duration.zero);
      expect(await log.readLastStartError(), contains('flutter-fail'));

      PlatformDispatcher.instance.onError!(
        StateError('platform-fail'),
        StackTrace.current,
      );
      await Future<void>.delayed(Duration.zero);
      expect(await log.readLastStartError(), contains('platform-fail'));
    },
  );

  test('display clip keeps the last-start text short', () {
    expect(clipStartupErrorForDisplay('short'), 'short');
    expect(clipStartupErrorForDisplay('x' * 500).endsWith('…'), isTrue);
  });
}
